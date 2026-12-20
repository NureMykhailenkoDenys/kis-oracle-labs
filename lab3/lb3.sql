--@@STEP audit_tables | Створення аудиторських таблиць та послідовностей | noecho
CREATE TABLE Audit_PI (
  Command_ID NUMBER(6) PRIMARY KEY,
  Table_Name VARCHAR2(30),
  Date_      VARCHAR2(30),
  Command    VARCHAR2(10));
CREATE SEQUENCE PI1_seq;

CREATE TABLE Audit_Update_PI (
  ID         NUMBER(6) PRIMARY KEY,
  Command_ID NUMBER(6) REFERENCES Audit_PI(Command_ID),
  Field_Name VARCHAR2(30),
  Old_       VARCHAR2(100),
  New_       VARCHAR2(100));
CREATE SEQUENCE PI2_seq;
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name IN ('AUDIT_PI', 'AUDIT_UPDATE_PI', 'PI1_SEQ', 'PI2_SEQ') ORDER BY 2, 1;

--@@STEP trg_stmt | Тригер пропозиції для аудиту команд до таблиці SALES | noecho
CREATE OR REPLACE TRIGGER Sales_Audit_Stmt
BEFORE INSERT OR UPDATE OR DELETE ON Sales
DECLARE
  v_cmd VARCHAR2(10);
BEGIN
  IF INSERTING THEN
    v_cmd := 'INSERT';
  ELSIF UPDATING THEN
    v_cmd := 'UPDATE';
  ELSE
    v_cmd := 'DELETE';
  END IF;
  INSERT INTO Audit_PI VALUES (PI1_seq.NEXTVAL, 'SALES', TO_CHAR(SYSDATE), v_cmd);
END;
/

COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'SALES_AUDIT_STMT';

--@@STEP trg_row | Тригер рядка для аудиту змін полів командою UPDATE | noecho
CREATE OR REPLACE TRIGGER Sales_Audit_Row
AFTER UPDATE ON Sales
FOR EACH ROW
DECLARE
  PROCEDURE log_change (p_field VARCHAR2, p_old VARCHAR2, p_new VARCHAR2) IS
  BEGIN
    IF NVL(p_old, '~') <> NVL(p_new, '~') THEN
      -- PI1_seq.CURRVAL - запис, створений тригером пропозиції для цієї команди
      INSERT INTO Audit_Update_PI
      VALUES (PI2_seq.NEXTVAL, PI1_seq.CURRVAL, p_field, p_old, p_new);
    END IF;
  END;
BEGIN
  log_change('CHECK_NO',  TO_CHAR(:OLD.Check_no),  TO_CHAR(:NEW.Check_no));
  log_change('GOOD_ID',   TO_CHAR(:OLD.Good_id),   TO_CHAR(:NEW.Good_id));
  log_change('DATE_SALE', TO_CHAR(:OLD.Date_sale), TO_CHAR(:NEW.Date_sale));
  log_change('QUANTITY',  TO_CHAR(:OLD.Quantity),  TO_CHAR(:NEW.Quantity));
END;
/

COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'SALES_AUDIT_ROW';

--@@STEP audit_test | Перевірка роботи тригерів аудиту
INSERT INTO Sales VALUES (Sales_seq.NEXTVAL, 1007, 4, SYSDATE, 2);
UPDATE Sales SET Quantity = Quantity + 1, Check_no = 1008 WHERE Check_no = 1007;
UPDATE Sales SET Quantity = 2 WHERE Sales_id IN (1, 2);
DELETE FROM Sales WHERE Check_no = 1008;
COMMIT;
COLUMN table_name FORMAT A8
COLUMN date_ FORMAT A10
SELECT * FROM Audit_PI ORDER BY Command_ID;
COLUMN field_name FORMAT A10
COLUMN old_ FORMAT A10
COLUMN new_ FORMAT A10
SELECT * FROM Audit_Update_PI ORDER BY ID;

--@@STEP trg_work | Тригер заборони змін у таблиці GOODS у вихідні та неробочий час | noecho
CREATE OR REPLACE TRIGGER goods_work
BEFORE INSERT OR DELETE OR UPDATE ON Goods
DECLARE
  not_on_weekends   EXCEPTION;
  non_working_hours EXCEPTION;
BEGIN
  /* перевірити на вихідні */
  IF TO_CHAR(SYSDATE, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') IN ('SAT', 'SUN') THEN
    RAISE not_on_weekends;
  END IF;
  /* перевірити на робочі години (8:00 .. 18:00) */
  IF TO_NUMBER(TO_CHAR(SYSDATE, 'HH24')) < 8 OR TO_NUMBER(TO_CHAR(SYSDATE, 'HH24')) >= 18 THEN
    RAISE non_working_hours;
  END IF;
EXCEPTION
  WHEN not_on_weekends THEN
    RAISE_APPLICATION_ERROR(-20324, 'May not change quantity of goods during the weekend');
  WHEN non_working_hours THEN
    RAISE_APPLICATION_ERROR(-20326, 'May not change quantity of goods during non-working hours');
END;
/

COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'GOODS_WORK';

--@@STEP work_test | Перевірка роботи тригера GOODS_WORK
SELECT TO_CHAR(SYSDATE, 'DD.MM.YYYY HH24:MI DY', 'NLS_DATE_LANGUAGE=ENGLISH') AS now FROM dual;
UPDATE Goods SET Quantity = Quantity + 1 WHERE Good_id = 1;
ALTER TRIGGER goods_work DISABLE;
UPDATE Goods SET Quantity = Quantity + 1 WHERE Good_id = 1;
ROLLBACK;

--@@STEP copy_obj | Завдання 3.4 (варіант 0): допоміжна таблиця, пакет-лічильник і тригер | noecho
CREATE TABLE Goods_Copy (
  Copy_id   NUMBER(6) PRIMARY KEY,
  Operation VARCHAR2(10),
  Good_id   NUMBER(4),
  Name      VARCHAR2(20),
  Price     NUMBER(10,2),
  Quantity  INTEGER,
  Copy_date DATE);
CREATE SEQUENCE Goods_Copy_seq;

-- лічильники рядків, що оновлюються / видаляються (зберігаються протягом сесії)
CREATE OR REPLACE PACKAGE trg_counter IS
  upd_cnt INTEGER := 0;
  del_cnt INTEGER := 0;
END trg_counter;
/

CREATE OR REPLACE TRIGGER Goods_Copy_Trg
AFTER UPDATE OR DELETE ON Goods
FOR EACH ROW
BEGIN
  IF UPDATING THEN
    trg_counter.upd_cnt := trg_counter.upd_cnt + 1;
    IF MOD(trg_counter.upd_cnt, 3) = 0 THEN
      INSERT INTO Goods_Copy VALUES (Goods_Copy_seq.NEXTVAL, 'UPDATE',
        :NEW.Good_id, :NEW.Name, :NEW.Price, :NEW.Quantity, SYSDATE);
    END IF;
  ELSIF DELETING THEN
    trg_counter.del_cnt := trg_counter.del_cnt + 1;
    IF MOD(trg_counter.del_cnt, 2) = 0 THEN
      INSERT INTO Goods_Copy VALUES (Goods_Copy_seq.NEXTVAL, 'DELETE',
        :OLD.Good_id, :OLD.Name, :OLD.Price, :OLD.Quantity, SYSDATE);
    END IF;
  END IF;
END;
/

COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name IN ('GOODS_COPY', 'GOODS_COPY_SEQ', 'TRG_COUNTER', 'GOODS_COPY_TRG') ORDER BY 2, 1;

--@@STEP copy_test | Перевірка роботи тригера GOODS_COPY_TRG
-- оновлюються 6 рядків: мають скопіюватися 3-й та 6-й
UPDATE Goods SET Quantity = Quantity + 10;
-- тестові товари без продажів для перевірки видалення
INSERT INTO Goods (Good_id, Dept_id, Name, Price, Quantity) VALUES (101, 4, 'JUICE', 40, 10);
INSERT INTO Goods (Good_id, Dept_id, Name, Price, Quantity) VALUES (102, 4, 'WATER', 15, 30);
INSERT INTO Goods (Good_id, Dept_id, Name, Price, Quantity) VALUES (103, 5, 'MILK', 38, 20);
-- видаляються 3 рядки: має скопіюватися 2-й
DELETE FROM Goods WHERE Good_id IN (101, 102, 103);
COMMIT;
COLUMN name FORMAT A12
COLUMN operation FORMAT A9
SELECT Copy_id, Operation, Good_id, Name, Price, Quantity FROM Goods_Copy ORDER BY Copy_id;

--@@STEP trg_info | Перегляд інформації про створені тригери
COLUMN trigger_name FORMAT A18
COLUMN trigger_type FORMAT A16
COLUMN triggering_event FORMAT A26
COLUMN table_name FORMAT A6
SELECT trigger_name, trigger_type, triggering_event, table_name, status
  FROM user_triggers ORDER BY trigger_name;
