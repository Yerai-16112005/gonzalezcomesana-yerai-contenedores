# Comandos y resultados

| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| 2. Revisión del Compose | `cat docker-compose.yml` | Revisar la configuración y las conexiones definidas en `docker-compose.yml`. | Se detecta que `ETL_DB_HOST` usa `localhost` por defecto. Dentro del contenedor `airflow`, `127.0.0.1:5432` apunta a sí mismo (donde no corre PostgreSQL), ya que el servicio `postgres` solo es accesible mediante su nombre DNS en la red interna de Docker Compose. |
| 2. Revisión Compose | `docker compose config -q` | Validar la sintaxis y resolución de variables de `docker-compose.yml`. | El comando finaliza sin errores ni advertencias. |
| 3. Arranque ETL | `docker compose up -d` y `docker compose ps` | Levantar los servicios `postgres` y `airflow` en segundo plano y comprobar su estado. | `postgres` pasa a estado `healthy` y `airflow` arranca escuchando en `127.0.0.1:8082`. |
| 3. Ejecución DAG | Ejecución manual de `etl_productos` en `http://localhost:8082` | Comprobar que las tareas `extraer`, `transformar` y `cargar` se ejecutan correctamente. | Ejecución finalizada en estado `Exitoso`. |
| 4. Verificación SQL | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Verificar la carga en la tabla `productos`, los nombres en mayúsculas sin espacios y el 21 % de IVA aplicado. | Filas insertadas correctamente con los nombres normalizados y los precios incrementados un 21 %. |
| 4. Reejecución DAG | Segunda ejecución manual de `etl_productos` y nueva consulta `SELECT` | Comprobar qué ocurre con el número de filas al volver a lanzar el DAG. | El número de filas se duplica al realizarse nuevas inserciones (`INSERT INTO`) con nuevos `id`. |