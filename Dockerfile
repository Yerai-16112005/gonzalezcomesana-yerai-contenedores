FROM apache/airflow:3.3.1-python3.14

COPY dags/etl_productos.py /opt/airflow/dags/etl_productos.py
COPY data/productos.csv /opt/airflow/data/productos.csv
