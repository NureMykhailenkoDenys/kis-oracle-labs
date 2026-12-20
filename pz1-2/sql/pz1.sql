--@@STEP tables | Створення таблиць бази даних магазину | noecho
CREATE TABLE Departments (
  Dept_id NUMBER(4)    NOT NULL PRIMARY KEY,
  Name    VARCHAR2(20) NOT NULL,
  Info    VARCHAR2(40) DEFAULT NULL)
PCTFREE 10
STORAGE (INITIAL 9K NEXT 9K PCTINCREASE 0 MAXEXTENTS 10);

CREATE TABLE Workers (
  Workers_id  NUMBER(5)    NOT NULL PRIMARY KEY,
  Name        VARCHAR2(20) NOT NULL,
  Address     VARCHAR2(40),
  Dept_id     NUMBER(4)    NOT NULL REFERENCES Departments(Dept_id),
  Information VARCHAR2(40))
PCTFREE 10
STORAGE (INITIAL 16K NEXT 16K PCTINCREASE 0);

CREATE TABLE Goods (
  Good_id     NUMBER(4)    NOT NULL PRIMARY KEY,
  Dept_id     NUMBER(4)    NOT NULL REFERENCES Departments(Dept_id),
  Name        VARCHAR2(20) NOT NULL,
  Price       NUMBER(10,2) CHECK (Price >= 0),
  Quantity    INTEGER      CHECK (Quantity >= 0),
  Producer    VARCHAR2(20),
  Description VARCHAR2(50),
  Extra_Info  JSON)
PCTFREE 20
STORAGE (INITIAL 32K NEXT 32K PCTINCREASE 0);

CREATE TABLE Sales (
  Sales_id  NUMBER(4) NOT NULL PRIMARY KEY,
  Check_no  NUMBER(6),
  Good_id   NUMBER(4) NOT NULL REFERENCES Goods(Good_id),
  Date_sale DATE      NOT NULL,
  Quantity  INTEGER   CHECK (Quantity > 0))
PCTFREE 5
STORAGE (INITIAL 64K NEXT 64K PCTINCREASE 0);

COLUMN table_name FORMAT A12
SELECT table_name, status FROM user_tables ORDER BY table_name;

--@@STEP insert | Заповнення таблиць | noecho
INSERT INTO Departments VALUES (1, 'Fruits', NULL);
INSERT INTO Departments VALUES (2, 'Vegetables', 'Fresh vegetables');
INSERT INTO Departments VALUES (3, 'Sweets', 'Confectionery');

INSERT INTO Workers VALUES (1, 'Ivanenko O.', 'Kharkiv, Nauky 14', 1, 'Manager');
INSERT INTO Workers VALUES (2, 'Petrenko I.', 'Kharkiv, Sumska 5', 2, 'Seller');
INSERT INTO Workers VALUES (3, 'Kovalenko M.', 'Kharkiv, Poltavska 8', 3, 'Seller');

INSERT INTO Goods VALUES (1, 1, 'APPLE', 12.50, 150, 'Ukrsad', NULL,
  '{"color":"red","weight":"1 kg","dimensions":{"length":20,"width":15,"height":10},"tags":["popular"]}');
INSERT INTO Goods VALUES (2, 1, 'BANANA', 45.00, 80, 'Ecuador Fruit', NULL,
  '{"color":"yellow","weight":"1 kg","tags":["discount"]}');
INSERT INTO Goods VALUES (3, 2, 'TOMATO', 60.00, 40, 'Kherson Farm', NULL,
  '{"color":"red","weight":"0.5 kg","dimensions":{"length":10,"width":10,"height":8}}');
INSERT INTO Goods VALUES (4, 2, 'POTATO', 18.00, 200, 'Volyn Agro', NULL,
  '{"color":"brown","weight":"2.5 kg","tags":["eco"]}');
INSERT INTO Goods VALUES (5, 3, 'CHOCOLATE', 85.00, 8, 'Roshen', NULL,
  '{"color":"black","weight":"0.1 kg","tags":["popular","eco"]}');
INSERT INTO Goods VALUES (6, 3, 'CAKE HONEY', 320.00, 5, 'Kyivkhlib', NULL,
  '{"color":"white","weight":"1 kg"}');

INSERT INTO Sales VALUES (1, 1001, 1, SYSDATE, 3);
INSERT INTO Sales VALUES (2, 1001, 5, SYSDATE, 1);
INSERT INTO Sales VALUES (3, 1002, 3, SYSDATE - 2, 2);
COMMIT;

--@@STEP select_all | Вміст заповнених таблиць
COLUMN name FORMAT A12
COLUMN info FORMAT A18
COLUMN address FORMAT A22
COLUMN information FORMAT A12
COLUMN producer FORMAT A14
SELECT * FROM Departments;
SELECT * FROM Workers;
SELECT Good_id, Dept_id, Name, Price, Quantity, Producer FROM Goods;
SELECT * FROM Sales;

--@@STEP seq | Створення послідовності та додавання рядків з її використанням
CREATE SEQUENCE SEQ_DEPT START WITH 4 INCREMENT BY 1;
INSERT INTO Departments VALUES (SEQ_DEPT.NEXTVAL, 'Drinks', 'Juice and water');
INSERT INTO Departments VALUES (SEQ_DEPT.NEXTVAL, 'Dairy', NULL);
COMMIT;
SELECT SEQ_DEPT.CURRVAL FROM dual;
SELECT * FROM Departments;

--@@STEP plan1 | План виконання запиту до створення індексу
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(USER)
EXPLAIN PLAN FOR
SELECT D.Name, SUM(G.Price * G.Quantity)
  FROM Departments D INNER JOIN Goods G ON D.Dept_id = G.Dept_id
 GROUP BY D.Name;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +COST'));

--@@STEP plan2 | Створення індексу та повторний перегляд плану
CREATE INDEX Name_Dept_idx ON Departments(Name);
EXPLAIN PLAN FOR
SELECT D.Name, SUM(G.Price * G.Quantity)
  FROM Departments D INNER JOIN Goods G ON D.Dept_id = G.Dept_id
 GROUP BY D.Name;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +COST'));

--@@STEP dict | Отримання інформації про параметри пам'яті зі словника даних
COLUMN table_name FORMAT A12
COLUMN tablespace_name FORMAT A10
SELECT table_name, tablespace_name, pct_free, initial_extent, next_extent, max_extents
  FROM user_tables ORDER BY table_name;
COLUMN segment_name FORMAT A14
SELECT segment_name, segment_type, bytes, extents FROM user_segments
 WHERE segment_type = 'TABLE' ORDER BY segment_name;
COLUMN name FORMAT A20
SELECT name, value FROM v$sga;
SHOW AUTOCOMMIT

--@@STEP synonym | Створення синоніму, надання привілеїв та вилучення синоніму
CREATE SYNONYM Gds FOR Goods;
SELECT Good_id, Name, Price FROM Gds WHERE Price > 50;
GRANT SELECT ON Goods TO stud2;
COLUMN grantee FORMAT A8
COLUMN privilege FORMAT A10
SELECT grantee, table_name, privilege FROM user_tab_privs_made WHERE table_name = 'GOODS';
DROP SYNONYM Gds;
SELECT synonym_name FROM user_synonyms;

--@@STEP view6 | Огляд про відділи, в яких не було покупок за останню годину
CREATE OR REPLACE VIEW Dept_No_Sales_Hour AS
SELECT D.Dept_id, D.Name, TO_CHAR(SYSDATE, 'HH24:MI') AS Check_time
  FROM Departments D
 WHERE NOT EXISTS (
       SELECT 1 FROM Sales S JOIN Goods G ON S.Good_id = G.Good_id
        WHERE G.Dept_id = D.Dept_id
          AND S.Date_sale > SYSDATE - 1/24);
COLUMN name FORMAT A12
COLUMN check_time FORMAT A10
SELECT S.Sales_id, G.Dept_id, TO_CHAR(S.Date_sale, 'DD.MM.YYYY HH24:MI') AS sale_time
  FROM Sales S JOIN Goods G ON S.Good_id = G.Good_id ORDER BY S.Sales_id;
SELECT * FROM Dept_No_Sales_Hour;

--@@STEP json1 | Завдання 1 з JSON: назви товарів та колір (JSON_VALUE)
COLUMN name FORMAT A12
COLUMN color FORMAT A10
SELECT Name, JSON_VALUE(Extra_Info, '$.color') AS color FROM Goods;

--@@STEP json6 | Завдання 6 з JSON: зміна кольору товару (JSON_TRANSFORM)
COLUMN extra FORMAT A70
SELECT Good_id, JSON_SERIALIZE(Extra_Info) AS extra FROM Goods WHERE Good_id = 5;
UPDATE Goods
   SET Extra_Info = JSON_TRANSFORM(Extra_Info, SET '$.color' = 'blue')
 WHERE Good_id = 5;
COMMIT;
SELECT Good_id, JSON_SERIALIZE(Extra_Info) AS extra FROM Goods WHERE Good_id = 5;
