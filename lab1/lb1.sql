--@@STEP f1 | Функція LESS_THAN_AVG: кількість товарів з ціною, меншою за середню
CREATE OR REPLACE FUNCTION LESS_THAN_AVG RETURN INTEGER AS
  ROW_COUNT INTEGER;
BEGIN
  SELECT COUNT(*) INTO ROW_COUNT FROM Goods
   WHERE Price < (SELECT AVG(Price) FROM Goods);
  RETURN ROW_COUNT;
END LESS_THAN_AVG;
/
SELECT AVG(Price) FROM Goods;
SELECT LESS_THAN_AVG FROM dual;

--@@STEP f2 | Функція COUNT_GOODS з параметром
CREATE OR REPLACE FUNCTION count_goods (new_price IN Goods.Price%TYPE)
RETURN INTEGER
IS
  temp_count INTEGER;
BEGIN
  SELECT COUNT(*) INTO temp_count FROM Goods WHERE Price < new_price;
  RETURN temp_count;
END count_goods;
/
SELECT count_goods(50) FROM dual;
SELECT count_goods(100) FROM dual;

--@@STEP p1 | Процедура INSERT_DEPT додавання відділу
CREATE SEQUENCE dept_seq START WITH 6;
CREATE OR REPLACE PROCEDURE insert_dept (
  new_name VARCHAR2,
  new_info VARCHAR2 DEFAULT 'New department') AS
BEGIN
  INSERT INTO Departments VALUES (dept_seq.NEXTVAL, new_name, new_info);
END insert_dept;
/
EXEC insert_dept('Bakery')
COLUMN name FORMAT A12
COLUMN info FORMAT A18
SELECT * FROM Departments WHERE Dept_id >= 6;

--@@STEP p2 | Процедура INS_SALE купівлі товару (доопрацьована) | noecho
CREATE SEQUENCE Sales_seq START WITH 4;
CREATE OR REPLACE PROCEDURE ins_sale (
  new_check     NUMBER,
  new_good_id   NUMBER,
  new_date      DATE    DEFAULT SYSDATE,
  need_quantity INTEGER DEFAULT 1) AS
  quantity1 INTEGER;
BEGIN
  SELECT Quantity INTO quantity1 FROM Goods WHERE Good_id = new_good_id;
  IF quantity1 < need_quantity THEN
    DBMS_OUTPUT.PUT_LINE('Не вистачає ' || (need_quantity - quantity1) || ' одиниць товару');
  ELSE
    -- товар не видаляємо (на нього посилаються записи Sales), а обнуляємо залишок
    UPDATE Goods SET Quantity = Quantity - need_quantity WHERE Good_id = new_good_id;
    INSERT INTO Sales VALUES (Sales_seq.NEXTVAL, new_check, new_good_id, new_date, need_quantity);
    COMMIT;
  END IF;
END ins_sale;
/
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name IN ('INS_SALE', 'SALES_SEQ');

--@@STEP p2call | Виклик INS_SALE у позиційній та іменній нотаціях
SET SERVEROUTPUT ON
-- позиційна нотація
EXEC ins_sale(1003, 2, SYSDATE, 5)
-- іменна нотація
EXEC ins_sale(new_check => 1004, new_good_id => 6, need_quantity => 5)
-- нестача товару
EXEC ins_sale(new_check => 1005, new_good_id => 5, need_quantity => 20)
COLUMN name FORMAT A12
SELECT Good_id, Name, Quantity FROM Goods WHERE Good_id IN (2, 5, 6);
SELECT * FROM Sales WHERE Sales_id >= 4;

--@@STEP t1 | Завдання 1.4.1 (варіант 0): процедура SET_PRICE_LABEL | noecho
CREATE OR REPLACE PROCEDURE set_price_label (
  p_dept_id Goods.Dept_id%TYPE,
  p_price   Goods.Price%TYPE) AS
BEGIN
  UPDATE Goods
     SET Description = CASE WHEN Price > p_price THEN 'Дорогий товар'
                            ELSE 'Дешевий товар' END
   WHERE Dept_id = p_dept_id;
  DBMS_OUTPUT.PUT_LINE('Оновлено товарів: ' || SQL%ROWCOUNT);
  COMMIT;
END set_price_label;
/
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'SET_PRICE_LABEL';

--@@STEP t1call | Виклик процедури SET_PRICE_LABEL
SET SERVEROUTPUT ON
COLUMN name FORMAT A12
COLUMN description FORMAT A16
SELECT Good_id, Name, Price, Description FROM Goods WHERE Dept_id = 1;
EXEC set_price_label(1, 20)
SELECT Good_id, Name, Price, Description FROM Goods WHERE Dept_id = 1;

--@@STEP t2 | Завдання 1.4.2 (варіант 0): функція GOODS_OF_DEPT | noecho
CREATE OR REPLACE FUNCTION goods_of_dept (p_dept_name Departments.Name%TYPE)
RETURN VARCHAR2 AS
  v_list VARCHAR2(2000);
BEGIN
  SELECT LISTAGG(G.Name, ', ') WITHIN GROUP (ORDER BY G.Name)
    INTO v_list
    FROM Goods G JOIN Departments D ON G.Dept_id = D.Dept_id
   WHERE UPPER(D.Name) = UPPER(p_dept_name);
  RETURN NVL(v_list, 'Товарів не знайдено');
END goods_of_dept;
/
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'GOODS_OF_DEPT';

--@@STEP t2call | Виклик функції GOODS_OF_DEPT
COLUMN result FORMAT A40
SELECT goods_of_dept('Fruits') AS result FROM dual;
SELECT goods_of_dept('sweets') AS result FROM dual;
SELECT goods_of_dept('Dairy') AS result FROM dual;
