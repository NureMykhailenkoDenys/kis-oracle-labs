--@@STEP spec | Специфікація пакета SHOP_PKG | noecho
CREATE OR REPLACE PACKAGE shop_pkg IS
  -- коди помилок, що генерує процедура change_price
  e_not_found  CONSTANT INTEGER := -20100;
  e_negative   CONSTANT INTEGER := -20101;
  e_big_disc   CONSTANT INTEGER := -20102;
  e_price_up   CONSTANT INTEGER := -20103;
  e_no_disc    CONSTANT INTEGER := -20104;
  e_more_disc  CONSTANT INTEGER := -20105;

  FUNCTION  count_goods (p_price Goods.Price%TYPE) RETURN INTEGER;
  PROCEDURE ins_sale (p_check NUMBER, p_good_id NUMBER, p_quantity INTEGER DEFAULT 1);
  -- 2.3.1 (варіант 0)
  PROCEDURE mark_goods_by_price (p_dept_id Goods.Dept_id%TYPE, p_price Goods.Price%TYPE);
  -- 2.3.2 (варіант 0)
  FUNCTION  goods_list (p_dept_name Departments.Name%TYPE) RETURN VARCHAR2;
  -- 2.3.3 (варіант 0)
  PROCEDURE discount_producer (p_producer Goods.Producer%TYPE, p_percent NUMBER);
  -- 3.4.1
  PROCEDURE change_price (p_good_id Goods.Good_id%TYPE, p_amount NUMBER);
END shop_pkg;
/

--@@STEP body | Тіло пакета SHOP_PKG | noecho
CREATE OR REPLACE PACKAGE BODY shop_pkg IS

  FUNCTION count_goods (p_price Goods.Price%TYPE) RETURN INTEGER IS
    v_cnt INTEGER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM Goods WHERE Price < p_price;
    RETURN v_cnt;
  END count_goods;

  PROCEDURE ins_sale (p_check NUMBER, p_good_id NUMBER, p_quantity INTEGER DEFAULT 1) IS
    v_qty Goods.Quantity%TYPE;
  BEGIN
    SELECT Quantity INTO v_qty FROM Goods WHERE Good_id = p_good_id;
    IF v_qty < p_quantity THEN
      DBMS_OUTPUT.PUT_LINE('Не вистачає ' || (p_quantity - v_qty) || ' одиниць товару');
    ELSE
      UPDATE Goods SET Quantity = Quantity - p_quantity WHERE Good_id = p_good_id;
      INSERT INTO Sales VALUES (Sales_seq.NEXTVAL, p_check, p_good_id, SYSDATE, p_quantity);
      COMMIT;
    END IF;
  END ins_sale;

  -- курсор з FOR UPDATE: позначає товари відділу як дорогі / дешеві
  PROCEDURE mark_goods_by_price (p_dept_id Goods.Dept_id%TYPE, p_price Goods.Price%TYPE) IS
    CURSOR c_goods IS
      SELECT Price FROM Goods WHERE Dept_id = p_dept_id FOR UPDATE OF Description;
  BEGIN
    FOR r IN c_goods LOOP
      UPDATE Goods
         SET Description = CASE WHEN r.Price > p_price THEN 'Дорогий товар'
                                ELSE 'Дешевий товар' END
       WHERE CURRENT OF c_goods;
    END LOOP;
    COMMIT;
  END mark_goods_by_price;

  -- курсорний цикл: формування рядка найменувань через кому
  FUNCTION goods_list (p_dept_name Departments.Name%TYPE) RETURN VARCHAR2 IS
    v_res VARCHAR2(2000);
  BEGIN
    FOR r IN (SELECT G.Name
                FROM Goods G JOIN Departments D ON G.Dept_id = D.Dept_id
               WHERE UPPER(D.Name) = UPPER(p_dept_name)
               ORDER BY G.Name) LOOP
      IF v_res IS NOT NULL THEN
        v_res := v_res || ', ';
      END IF;
      v_res := v_res || r.Name;
    END LOOP;
    RETURN v_res;
  END goods_list;

  -- явний курсор з OPEN / FETCH / CLOSE та WHERE CURRENT OF
  PROCEDURE discount_producer (p_producer Goods.Producer%TYPE, p_percent NUMBER) IS
    CURSOR c_prod IS
      SELECT Good_id, Name, Price FROM Goods
       WHERE UPPER(Producer) = UPPER(p_producer) FOR UPDATE OF Price;
    v_rec c_prod%ROWTYPE;
  BEGIN
    OPEN c_prod;
    LOOP
      FETCH c_prod INTO v_rec;
      EXIT WHEN c_prod%NOTFOUND;
      UPDATE Goods SET Price = ROUND(Price * (1 - p_percent / 100), 2)
       WHERE CURRENT OF c_prod;
      DBMS_OUTPUT.PUT_LINE(v_rec.Name || ': ' || v_rec.Price || ' -> '
                           || ROUND(v_rec.Price * (1 - p_percent / 100), 2));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Знижено ціну товарів: ' || c_prod%ROWCOUNT);
    CLOSE c_prod;
    COMMIT;
  END discount_producer;

  -- зниження ціни товару на вказану суму з обробкою виключних ситуацій
  PROCEDURE change_price (p_good_id Goods.Good_id%TYPE, p_amount NUMBER) IS
    v_price     Goods.Price%TYPE;
    v_qty       Goods.Quantity%TYPE;
    v_new       NUMBER;
    v_reduction NUMBER;
  BEGIN
    SELECT Price, Quantity INTO v_price, v_qty FROM Goods WHERE Good_id = p_good_id;
    v_new       := v_price - p_amount;
    v_reduction := p_amount / v_price * 100;

    IF v_new < 0 THEN
      RAISE_APPLICATION_ERROR(e_negative, 'Негативна ціна');
    ELSIF v_new > v_price THEN
      RAISE_APPLICATION_ERROR(e_price_up, 'Подорожчання');
    ELSIF v_new < v_price / 2 THEN
      RAISE_APPLICATION_ERROR(e_big_disc, 'Зниження ціни більше, ніж на 50%');
    ELSIF v_qty < 10 THEN
      RAISE_APPLICATION_ERROR(e_no_disc, 'Знижка не потрібна');
    ELSIF v_qty > 100 AND v_reduction BETWEEN 30 AND 50 THEN
      RAISE_APPLICATION_ERROR(e_more_disc, 'Збільшити знижку на 10%');
    END IF;

    UPDATE Goods SET Price = v_new WHERE Good_id = p_good_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Ціну змінено: ' || v_price || ' -> ' || v_new);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(e_not_found, 'Товар з id=' || p_good_id || ' не знайдено');
  END change_price;

END shop_pkg;
/
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'SHOP_PKG';

--@@STEP t1 | Завдання 2.3.1: процедура з курсором FOR UPDATE
SET SERVEROUTPUT ON
COLUMN name FORMAT A12
COLUMN description FORMAT A16
SELECT Good_id, Name, Price, Description FROM Goods WHERE Dept_id = 2;
EXEC shop_pkg.mark_goods_by_price(2, 30)
SELECT Good_id, Name, Price, Description FROM Goods WHERE Dept_id = 2;

--@@STEP t2 | Завдання 2.3.2: функція формування рядка через кому
COLUMN result FORMAT A40
SELECT shop_pkg.goods_list('Fruits') AS result FROM dual;
SELECT shop_pkg.goods_list('Vegetables') AS result FROM dual;

--@@STEP t3 | Завдання 2.3.3: зниження ціни товарів виробника з використанням курсора
SET SERVEROUTPUT ON
EXEC shop_pkg.discount_producer('Roshen', 10)
COLUMN name FORMAT A12
COLUMN producer FORMAT A10
SELECT Good_id, Name, Producer, Price FROM Goods WHERE Producer = 'Roshen';

--@@STEP t4 | Завдання 3.4.1: виклики CHANGE_PRICE з різними параметрами
SET SERVEROUTPUT ON
COLUMN name FORMAT A12
SELECT Good_id, Name, Price, Quantity FROM Goods WHERE Good_id IN (3, 4, 5) ORDER BY Good_id;
EXEC shop_pkg.change_price(3, 70)
EXEC shop_pkg.change_price(3, -10)
EXEC shop_pkg.change_price(3, 40)
EXEC shop_pkg.change_price(5, 5)
EXEC shop_pkg.change_price(4, 7)
EXEC shop_pkg.change_price(99, 1)
EXEC shop_pkg.change_price(3, 6)
SELECT Good_id, Name, Price, Quantity FROM Goods WHERE Good_id = 3;

--@@STEP t5 | Завдання 3.4.3: виклик пакетованих підпрограм з анонімного блоку
SET SERVEROUTPUT ON
DECLARE
  v_cnt INTEGER;
BEGIN
  v_cnt := shop_pkg.count_goods(50);
  DBMS_OUTPUT.PUT_LINE('Товарів дешевше 50: ' || v_cnt);
  shop_pkg.ins_sale(1006, 1, 10);
  DBMS_OUTPUT.PUT_LINE('Продаж зафіксовано');
  shop_pkg.change_price(1, 100);
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Перехоплено помилку ' || SQLCODE || ': ' || SQLERRM);
END;
/
COLUMN object_name FORMAT A12
COLUMN object_type FORMAT A14
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'SHOP_PKG';
