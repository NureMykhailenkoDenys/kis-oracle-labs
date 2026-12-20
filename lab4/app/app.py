"""ЛБ4. Клієнтське застосування (backend REST API) для БД магазину в Oracle.

Запуск:  python -m uvicorn app:app --port 8000
Swagger: http://localhost:8000/docs
"""
import os

import oracledb
from fastapi import FastAPI, HTTPException, Query
from pydantic import BaseModel, Field

DSN = os.environ.get("KIS_DSN", "localhost:1521/FREEPDB1")
USER = os.environ.get("KIS_USER", "scott")
PASSWORD = os.environ.get("KIS_PASSWORD", "tiger")

pool = oracledb.create_pool(user=USER, password=PASSWORD, dsn=DSN, min=1, max=4)
app = FastAPI(title="Shop API (Oracle)", version="1.0",
              description="Клієнтське застосування до БД магазину: перегляд даних, "
                          "виклик збережених процедур і функцій пакета SHOP_PKG.")


def query(sql, **params):
    with pool.acquire() as conn, conn.cursor() as cur:
        cur.execute(sql, params)
        cols = [c[0].lower() for c in cur.description]
        return [dict(zip(cols, row)) for row in cur.fetchall()]


def oracle_error(exc: oracledb.DatabaseError):
    err = exc.args[0]
    msg = err.message.split("\n")[0]
    # користувацькі виключення сервера (RAISE_APPLICATION_ERROR -20000..-20999)
    if 20000 <= err.code <= 20999:
        text = msg.split(":", 1)[1].strip() if ":" in msg else msg
        raise HTTPException(status_code=400, detail={"error_code": f"ORA-{err.code}", "message": text})
    raise HTTPException(status_code=500, detail={"error_code": f"ORA-{err.code:05d}", "message": msg})


# ---------- 1. Перегляд інформації з пов'язаних таблиць ----------
@app.get("/departments", tags=["Перегляд даних"], summary="Список відділів")
def departments():
    return query("SELECT dept_id, name, info FROM departments ORDER BY dept_id")


@app.get("/goods", tags=["Перегляд даних"], summary="Товари з назвами відділів (JOIN)")
def goods(dept_id: int | None = Query(None, description="Фільтр за відділом")):
    sql = """SELECT g.good_id, g.name, d.name AS department, g.price, g.quantity,
                    g.producer, g.description,
                    JSON_VALUE(g.extra_info, '$.color') AS color
               FROM goods g JOIN departments d ON g.dept_id = d.dept_id
              WHERE (:dept_id IS NULL OR g.dept_id = :dept_id)
              ORDER BY g.good_id"""
    return query(sql, dept_id=dept_id)


@app.get("/sales", tags=["Перегляд даних"], summary="Продажі з товарами та відділами (JOIN 3 таблиць)")
def sales():
    sql = """SELECT s.sales_id, s.check_no, g.name AS good, d.name AS department,
                    TO_CHAR(s.date_sale, 'DD.MM.YYYY HH24:MI') AS date_sale,
                    s.quantity, s.quantity * g.price AS amount
               FROM sales s JOIN goods g ON s.good_id = g.good_id
                            JOIN departments d ON g.dept_id = d.dept_id
              ORDER BY s.sales_id"""
    return query(sql)


# ---------- 2. Виклик збереженої процедури з параметрами ----------
class MarkGoods(BaseModel):
    dept_id: int = Field(..., examples=[1])
    price: float = Field(..., examples=[20])


@app.post("/procedures/mark-goods-by-price", tags=["Процедури та функції"],
          summary="Виклик shop_pkg.mark_goods_by_price(dept_id, price)")
def mark_goods(body: MarkGoods):
    try:
        with pool.acquire() as conn, conn.cursor() as cur:
            cur.callproc("shop_pkg.mark_goods_by_price", [body.dept_id, body.price])
    except oracledb.DatabaseError as exc:
        oracle_error(exc)
    return {"status": "ok", "goods": goods(body.dept_id)}


# ---------- 3. Виконання функції з виведенням результату ----------
@app.get("/functions/goods-list", tags=["Процедури та функції"],
         summary="Виклик функції shop_pkg.goods_list(назва відділу)")
def goods_list(dept_name: str = Query(..., examples=["Fruits"])):
    try:
        with pool.acquire() as conn, conn.cursor() as cur:
            res = cur.callfunc("shop_pkg.goods_list", oracledb.DB_TYPE_VARCHAR, [dept_name])
    except oracledb.DatabaseError as exc:
        oracle_error(exc)
    return {"department": dept_name, "goods": res}


# ---------- 4. Обробка виключення, згенерованого сервером ----------
class ChangePrice(BaseModel):
    good_id: int = Field(..., examples=[3])
    amount: float = Field(..., description="На скільки знизити ціну", examples=[70])


@app.post("/procedures/change-price", tags=["Процедури та функції"],
          summary="Виклик shop_pkg.change_price (серверні виключення -20100..-20105)",
          responses={400: {"description": "Користувацьке виключення Oracle"}})
def change_price(body: ChangePrice):
    try:
        with pool.acquire() as conn, conn.cursor() as cur:
            cur.callproc("shop_pkg.change_price", [body.good_id, body.amount])
    except oracledb.DatabaseError as exc:
        oracle_error(exc)
    row = query("SELECT good_id, name, price FROM goods WHERE good_id = :id", id=body.good_id)
    return {"status": "ok", "good": row[0]}
