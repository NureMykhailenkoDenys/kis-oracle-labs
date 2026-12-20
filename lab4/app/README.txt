Клієнтське застосування (REST API) для БД магазину в Oracle

Потрібно: Python 3.10+, Oracle з БД магазину (схема SCOTT, сервіс FREEPDB1)
та пакетом SHOP_PKG з лабораторної роботи №2.

Запуск:
  pip install -r requirements.txt
  python -m uvicorn app:app --port 8000

Swagger UI: http://localhost:8000/docs

Параметри підключення (необов'язково, змінні середовища):
  KIS_DSN=localhost:1521/FREEPDB1  KIS_USER=scott  KIS_PASSWORD=tiger
