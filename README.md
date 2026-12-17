# Entrega final — ETL con Airflow y PostgreSQL

## Alumno y repositorio

- **Nombre:** Yerai Gonzalez Comesaña
- **URL del repositorio:** `https://github.com/Yerai-16112005/gonzalezcomesana-yerai-contenedores`

## Requisitos

- **Sistema operativo:** Fedora 45
- **Minikube:** `v1.39.0` (driver `docker`, Kubernetes `v1.37.0`)
- **Docker / Docker Compose / kubectl:** *29.10.2/v5.8.1/v1.37.2*

## Arrancar el proyecto

1. Copia `.env.example` a `.env` y utiliza una contraseña local de prueba:
   ```bash
   cp .env.example .env
   ```
2. Valida la configuración de Compose:
   ```bash
   docker compose config -q
   ```
3. Arranca los servicios en segundo plano y comprueba su estado:
   ```bash
   docker compose up -d
   docker compose ps
   ```
4. Abre Airflow en [http://localhost:8082](http://localhost:8082).
5. Ejecuta manualmente el DAG `etl_productos`.

### Servicios y fallo inicial corregido

El stack define dos servicios principales:
- **`postgres`** (`postgres:18-alpine`): almacena tanto la base de metadatos `airflow` como la base de destino `datos` (creada mediante `postgres-init/01-crear-base-datos.sql`). Incluye un *healthcheck* con `pg_isready` y un volumen con nombre (`postgres_data`).
- **`airflow`** (`apache/airflow:3.3.1-python3.14`): se ejecuta en modo `standalone` con `LocalExecutor`, monta `dags/` y `data/` en modo lectura y depende de que `postgres` esté en estado `healthy`.

En la configuración inicial, la conexión de metadatos (`AIRFLOW__DATABASE__SQL_ALCHEMY_CONN`) apuntaba correctamente al servicio `postgres`, pero la variable **`ETL_DB_HOST`** tenía `localhost` por defecto. Dentro del contenedor de Airflow, `localhost` (`127.0.0.1`) apunta al propio contenedor y no a PostgreSQL. Se corrigió cambiando `ETL_DB_HOST` a `postgres` tanto en `.env` como en el valor por defecto de `docker-compose.yml` (`${ETL_DB_HOST:-postgres}`). El diagnóstico detallado está documentado en [`FALLOS.md`](./FALLOS.md).

## Comprobar la ETL

```bash
docker compose exec postgres psql -U airflow -d datos \
  -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"
```

El DAG `etl_productos` ejecuta tres tareas encadenadas (`extraer >> transformar >> cargar`):
1. **`extraer`**: lee las filas de `/opt/airflow/data/productos.csv`.
2. **`transformar`**: elimina espacios y pasa el nombre a mayúsculas (`strip().upper()`), y calcula el precio con un 21 % de IVA redondeado a dos decimales (`round(precio * 1.21, 2)`).
3. **`cargar`**: crea la tabla `productos` si no existe e inserta los registros en la base `datos`.

Resultado tras la primera ejecución (3 filas):
- `TECLADO` — `24.20`
- `RATON` — `12.10`
- `PANTALLA` — `121.00`

Cada nueva ejecución del DAG vuelve a insertar las 3 filas (tras la segunda hay **6**), porque la tarea `cargar` hace `INSERT INTO` sin `TRUNCATE` ni `ON CONFLICT` (carga no idempotente). La captura de la consulta se tomó con una sola ejecución cargada, por eso muestra 3 filas. Las evidencias y los comandos están en [`evidencias/`](./evidencias/) y [`COMANDOS.md`](./COMANDOS.md).

## Persistencia y limpieza

Para comprobar la persistencia se ejecutó `docker compose down`, seguido de `docker compose up -d` y una nueva consulta `SELECT` sobre `productos`. Las **3 filas** que había (mismos `id`) se conservaron gracias al volumen con nombre `postgres_data`.

- **Detener sin borrar los datos:**
  ```bash
  docker compose down
  ```
- **Detener y eliminar también los volúmenes y bases de datos:**
  ```bash
  docker compose down -v
  ```

## Imagen de Docker y Deployment local

### Construcción y verificación de la imagen

Se completó el [`Dockerfile`](./Dockerfile) partiendo de `apache/airflow:3.3.1-python3.14` con dos instrucciones `COPY`:
- `COPY dags/etl_productos.py /opt/airflow/dags/etl_productos.py`
- `COPY data/productos.csv /opt/airflow/data/productos.csv`

```bash
docker build -t airflow-etl:1.0 .
docker run --rm --entrypoint ls airflow-etl:1.0 /opt/airflow/dags/etl_productos.py /opt/airflow/data/productos.csv
```

La verificación confirmó ambos archivos dentro de la imagen sin montar carpetas.

### Deployment en Minikube

El manifiesto [`k8s/airflow-deployment.yaml`](./k8s/airflow-deployment.yaml) despliega **1 réplica** usando la imagen local `airflow-etl:1.0` (`imagePullPolicy: Never`) con SQLite interno para metadatos.

```bash
minikube start --driver=docker
minikube image load airflow-etl:1.0
kubectl --context=minikube apply -f k8s/airflow-deployment.yaml
kubectl --context=minikube rollout status deployment/airflow-etl --timeout=180s
kubectl --context=minikube get deployment airflow-etl
```

Tras confirmar el estado `1/1`, se expuso la interfaz web en el puerto `8083`:

```bash
kubectl --context=minikube port-forward deployment/airflow-etl 8083:8080
```

En `http://localhost:8083/dags` se verificó que el DAG `etl_productos` aparece listado correctamente (sin ejecutarlo en Kubernetes, ya que la ETL y PostgreSQL permanecen en Compose).

Para retirar el Deployment al terminar:

```bash
kubectl --context=minikube delete -f k8s/airflow-deployment.yaml
```

## Conclusiones

Esta práctica permitió afianzar el funcionamiento de la red interna en Docker Compose (resolución DNS por nombre de servicio frente a `localhost`), la diferencia entre variables de plantilla en `docker-compose.yml` y configuración privada en `.env`, la persistencia mediante volúmenes con nombre, el empaquetado de artefactos en una imagen propia de Docker y su despliegue básico en Kubernetes con Minikube.

Como mejora para un entorno real, se podría hacer idempotente la carga en PostgreSQL (por ejemplo, definiendo una clave única y usando `ON CONFLICT`) y añadir un archivo de credenciales/secretos de Kubernetes y una base de datos persistente si se quisiera ejecutar la ETL también en el clúster.
