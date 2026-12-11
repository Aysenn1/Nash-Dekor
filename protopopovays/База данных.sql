-- Компания «Наш декор». Схема для задания 09.02.07, вариант 2.
-- MySQL 8.0.16 или новее. Скрипт не удаляет таблицы и строки.
SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS protopopovays
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE protopopovays;

CREATE TABLE IF NOT EXISTS product_types (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    coefficient DECIMAL(8, 4) NOT NULL,
    CONSTRAINT uq_product_type_name UNIQUE (name),
    CONSTRAINT chk_product_type_coefficient CHECK (coefficient > 0)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS material_types (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    defect_rate DECIMAL(7, 5) NOT NULL,
    CONSTRAINT uq_material_type_name UNIQUE (name),
    CONSTRAINT chk_material_type_defect CHECK (defect_rate >= 0 AND defect_rate < 1)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS products (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    product_type_id INT UNSIGNED NOT NULL,
    name VARCHAR(255) NOT NULL,
    article VARCHAR(30) NOT NULL,
    min_partner_price DECIMAL(12, 2) NOT NULL,
    roll_width DECIMAL(8, 2) NOT NULL,
    CONSTRAINT fk_product_type
        FOREIGN KEY (product_type_id) REFERENCES product_types (id),
    CONSTRAINT chk_partner_price CHECK (min_partner_price >= 0),
    CONSTRAINT chk_roll_width CHECK (roll_width >= 0)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS materials (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    material_type_id INT UNSIGNED NOT NULL,
    name VARCHAR(255) NOT NULL,
    unit_price DECIMAL(12, 2) NOT NULL,
    stock_quantity DECIMAL(12, 4) NOT NULL,
    min_stock_quantity DECIMAL(12, 4) NOT NULL,
    package_quantity DECIMAL(12, 4) NOT NULL,
    unit_name VARCHAR(20) NOT NULL,
    CONSTRAINT fk_material_type
        FOREIGN KEY (material_type_id) REFERENCES material_types (id),
    CONSTRAINT chk_material_price CHECK (unit_price >= 0),
    CONSTRAINT chk_material_stock CHECK (stock_quantity >= 0),
    CONSTRAINT chk_material_min_stock CHECK (min_stock_quantity >= 0),
    CONSTRAINT chk_material_package CHECK (package_quantity > 0)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS product_materials (
    product_id INT UNSIGNED NOT NULL,
    material_id INT UNSIGNED NOT NULL,
    quantity DECIMAL(12, 4) NOT NULL,
    PRIMARY KEY (product_id, material_id),
    CONSTRAINT fk_recipe_product
        FOREIGN KEY (product_id) REFERENCES products (id),
    CONSTRAINT fk_recipe_material
        FOREIGN KEY (material_id) REFERENCES materials (id),
    CONSTRAINT chk_material_quantity CHECK (quantity >= 0)
) ENGINE = InnoDB;

DROP FUNCTION IF EXISTS calculate_product_cost;

DELIMITER $$

CREATE FUNCTION calculate_product_cost(p_product_id INT UNSIGNED)
RETURNS DECIMAL(24, 2)
READS SQL DATA
BEGIN
    DECLARE product_cost DECIMAL(24, 2);

    IF NOT EXISTS (SELECT 1 FROM products WHERE id = p_product_id) THEN
        RETURN NULL;
    END IF;

    -- Округление применяется к итоговой сумме.
    SELECT ROUND(COALESCE(SUM(pm.quantity * m.unit_price), 0), 2)
      INTO product_cost
      FROM product_materials AS pm
      INNER JOIN materials AS m ON m.id = pm.material_id
     WHERE pm.product_id = p_product_id;

    RETURN product_cost;
END$$

DELIMITER ;

CREATE OR REPLACE VIEW product_catalog AS
SELECT
    p.id AS product_id,
    pt.name AS product_type,
    p.name AS product_name,
    p.article,
    p.min_partner_price,
    p.roll_width,
    calculate_product_cost(p.id) AS material_cost
FROM products AS p
INNER JOIN product_types AS pt ON pt.id = p.product_type_id;

-- Компания «Наш декор». Данные из пяти Excel-файлов варианта 2.
-- Записи сопоставляются по названиям. Уже существующие данные сохраняются.
SET NAMES utf8mb4;
USE protopopovays;

DROP PROCEDURE IF EXISTS seed_nash_dekor_exam;

DELIMITER $$

CREATE PROCEDURE seed_nash_dekor_exam()
BEGIN
    DECLARE import_locked INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        IF import_locked = 1 THEN
            DO RELEASE_LOCK('protopopovays_import');
        END IF;
        RESIGNAL;
    END;

    SELECT GET_LOCK('protopopovays_import', 10) INTO import_locked;
    IF import_locked IS NULL OR import_locked <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Другой импорт уже выполняется.';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS seed_product_types, seed_material_types,
        seed_products, seed_materials, seed_product_materials;

    CREATE TEMPORARY TABLE seed_product_types (
        name VARCHAR(100) PRIMARY KEY,
        source_order INT UNSIGNED NOT NULL AUTO_INCREMENT UNIQUE,
        coefficient DECIMAL(8, 4) NOT NULL
    ) ENGINE = InnoDB;

    CREATE TEMPORARY TABLE seed_material_types (
        name VARCHAR(100) PRIMARY KEY,
        source_order INT UNSIGNED NOT NULL AUTO_INCREMENT UNIQUE,
        defect_rate DECIMAL(7, 5) NOT NULL
    ) ENGINE = InnoDB;

    CREATE TEMPORARY TABLE seed_products (
        name VARCHAR(255) PRIMARY KEY,
        source_order INT UNSIGNED NOT NULL AUTO_INCREMENT UNIQUE,
        type_name VARCHAR(100) NOT NULL,
        article VARCHAR(30) NOT NULL,
        min_partner_price DECIMAL(12, 2) NOT NULL,
        roll_width DECIMAL(8, 2) NOT NULL
    ) ENGINE = InnoDB;

    CREATE TEMPORARY TABLE seed_materials (
        name VARCHAR(255) PRIMARY KEY,
        source_order INT UNSIGNED NOT NULL AUTO_INCREMENT UNIQUE,
        type_name VARCHAR(100) NOT NULL,
        unit_price DECIMAL(12, 2) NOT NULL,
        stock_quantity DECIMAL(12, 4) NOT NULL,
        min_stock_quantity DECIMAL(12, 4) NOT NULL,
        package_quantity DECIMAL(12, 4) NOT NULL,
        unit_name VARCHAR(20) NOT NULL
    ) ENGINE = InnoDB;

    CREATE TEMPORARY TABLE seed_product_materials (
        product_name VARCHAR(255) NOT NULL,
        material_name VARCHAR(255) NOT NULL,
        quantity DECIMAL(12, 4) NOT NULL,
        PRIMARY KEY (product_name, material_name)
    ) ENGINE = InnoDB;

    START TRANSACTION;

    INSERT INTO seed_product_types (name, coefficient)
    VALUES
        ('Декоративные обои', 5.5),
        ('Фотообои', 7.54),
        ('Обои под покраску', 3.25),
        ('Стеклообои', 2.5);

    INSERT INTO seed_material_types (name, defect_rate)
    VALUES
        ('Бумага', 0.007),
        ('Краска', 0.005),
        ('Клей', 0.0015),
        ('Дисперсия', 0.002);

    INSERT INTO seed_products (name, type_name, article, min_partner_price, roll_width)
    VALUES
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Декоративные обои', '1549922', 16950, 0.91),
        ('Фотообои флизелиновые Горы 500x270 см', 'Фотообои', '2018556', 15880, 0.5),
        ('Обои под покраску флизелиновые Рельеф', 'Обои под покраску', '3028272', 11080, 0.75),
        ('Стеклообои Рогожка белые', 'Стеклообои', '4029272', 5898, 1),
        ('Обои флизелиновые Эвелин светло-серые', 'Декоративные обои', '1028248', 15200, 1.06),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Фотообои', '2118827', 12500.96, 0.3),
        ('Обои под покраску флизелиновые цвет белый', 'Обои под покраску', '3130981', 4320.56, 1.06),
        ('Стеклохолст', 'Стеклообои', '4029784', 2998.99, 1),
        ('Флизелиновые обои Принт Вензель серые', 'Декоративные обои', '1658953', 16200.96, 0.68),
        ('Фотообои флизелиновые Узор 300x270 см', 'Фотообои', '2026662', 8780.69, 0.3),
        ('Обои под покраску флизелиновые Кирпичная стена', 'Обои под покраску', '3159043', 15750, 1.06),
        ('Стеклообои Средняя елка белые', 'Стеклообои', '4588376', 5500, 1),
        ('Обои бумажные Полосы цвет бежевый', 'Декоративные обои', '1758375', 13500.96, 0.68),
        ('Фотообои Тропики 290x260 см', 'Фотообои', '2759324', 6980, 0.29),
        ('Обои под покраску Рисунок Штукатурка белые', 'Обои под покраску', '3118827', 5890, 1.06),
        ('Стеклообои Геометрические фигуры белые', 'Стеклообои', '4559898', 5369, 1),
        ('Обои флизелиновые Лилия бежевые', 'Декоративные обои', '1259474', 9750.79, 1.06),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Фотообои', '2115947', 16850, 0.3),
        ('Обои под покраску флизелиновые однотонные цвет белый', 'Обои под покраску', '3033136', 3390, 1.06),
        ('Стеклохолст малярный Паутинка', 'Стеклообои', '4028048', 1750, 1);

    INSERT INTO seed_materials (name, type_name, unit_price, stock_quantity, min_stock_quantity, package_quantity, unit_name)
    VALUES
        ('Бумага-основа с покрытием для флизелиновых обоев', 'Бумага', 1700, 2500, 1000, 100, 'рул'),
        ('Бумага-основа для флизелиновых обоев', 'Бумага', 1500, 3000, 1000, 100, 'рул'),
        ('Бумага обойная для вспененных виниловых обоев', 'Бумага', 1200, 1500, 1000, 100, 'рул'),
        ('Концентрат водоразбавляемой печатной краски', 'Краска', 1500, 550, 500, 200, 'кг'),
        ('Перламутровый пигмент', 'Краска', 3100, 200, 100, 10, 'кг'),
        ('Сухой клей на основе ПВС', 'Клей', 360, 700, 500, 50, 'кг'),
        ('Флизелин', 'Бумага', 1600, 2000, 1000, 140, 'рул'),
        ('Стирол-акриловая дисперсия для производства обоев', 'Дисперсия', 14.9, 2000, 880, 220, 'л'),
        ('Стирол-акриловая дисперсия для гидрофобных покрытий', 'Дисперсия', 14.9, 1200, 880, 220, 'л'),
        ('Акрилат-винилацетатная дисперсия для производства бумаги', 'Дисперсия', 15.5, 1000, 660, 220, 'л'),
        ('Цветная пластизоль', 'Краска', 650, 200, 100, 5, 'кг'),
        ('Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 'Клей', 170, 800, 660, 220, 'л'),
        ('Водорастворимая краска водная', 'Краска', 500, 400, 300, 25, 'кг'),
        ('Диспергатор минеральных пигментов и наполнителей', 'Дисперсия', 16, 400, 360, 120, 'л'),
        ('Ассоциативный акриловый загуститель', 'Дисперсия', 16.5, 400, 360, 120, 'л'),
        ('Водорастворимая краска спецводная', 'Краска', 700, 350, 300, 25, 'кг'),
        ('Металлический пигмент', 'Краска', 4100, 250, 100, 15, 'кг'),
        ('Акриловая дисперсия', 'Дисперсия', 14.9, 1000, 880, 220, 'л'),
        ('Бумага-основа для обоев марки АФ', 'Бумага', 1200, 2000, 1000, 100, 'рул'),
        ('Бумага с подложкой устойчивая к атмосферным воздействиям', 'Бумага', 3500, 2000, 800, 50, 'рул');

    INSERT INTO seed_product_materials (product_name, material_name, quantity)
    VALUES
        ('Обои флизелиновые Эвелин светло-серые', 'Акрилат-винилацетатная дисперсия для производства бумаги', 1.95),
        ('Стеклообои Средняя елка белые', 'Акрилат-винилацетатная дисперсия для производства бумаги', 0.21),
        ('Фотообои Тропики 290x260 см', 'Акриловая дисперсия', 1.5),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Акриловая дисперсия', 1),
        ('Фотообои флизелиновые Узор 300x270 см', 'Акриловая дисперсия', 1),
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Ассоциативный акриловый загуститель', 0.5),
        ('Стеклообои Геометрические фигуры белые', 'Ассоциативный акриловый загуститель', 0.5),
        ('Обои под покраску флизелиновые Кирпичная стена', 'Бумага обойная для вспененных виниловых обоев', 2.55),
        ('Стеклообои Геометрические фигуры белые', 'Бумага обойная для вспененных виниловых обоев', 3.6),
        ('Стеклообои Средняя елка белые', 'Бумага обойная для вспененных виниловых обоев', 2.5),
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Бумага с подложкой устойчивая к атмосферным воздействиям', 2.9),
        ('Обои под покраску флизелиновые Кирпичная стена', 'Бумага с подложкой устойчивая к атмосферным воздействиям', 2.55),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Бумага с подложкой устойчивая к атмосферным воздействиям', 1.8),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Бумага с подложкой устойчивая к атмосферным воздействиям', 2.2),
        ('Фотообои флизелиновые Горы 500x270 см', 'Бумага с подложкой устойчивая к атмосферным воздействиям', 3.4),
        ('Обои бумажные Полосы цвет бежевый', 'Бумага-основа для обоев марки АФ', 3.6),
        ('Обои под покраску Рисунок Штукатурка белые', 'Бумага-основа для обоев марки АФ', 3.7),
        ('Фотообои Тропики 290x260 см', 'Бумага-основа для обоев марки АФ', 1.6),
        ('Фотообои флизелиновые Узор 300x270 см', 'Бумага-основа для обоев марки АФ', 3.56),
        ('Обои флизелиновые Эвелин светло-серые', 'Бумага-основа для флизелиновых обоев', 4.6),
        ('Обои под покраску флизелиновые Рельеф', 'Бумага-основа с покрытием для флизелиновых обоев', 2.5),
        ('Флизелиновые обои Принт Вензель серые', 'Бумага-основа с покрытием для флизелиновых обоев', 3.5),
        ('Обои флизелиновые Эвелин светло-серые', 'Водорастворимая краска спецводная', 3.5),
        ('Флизелиновые обои Принт Вензель серые', 'Водорастворимая краска спецводная', 5.25),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Водорастворимая краска спецводная', 5),
        ('Фотообои флизелиновые Узор 300x270 см', 'Водорастворимая краска спецводная', 3.5),
        ('Обои бумажные Полосы цвет бежевый', 'Водорастворимая краска водная', 4.75),
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Водорастворимая краска водная', 3),
        ('Обои под покраску Рисунок Штукатурка белые', 'Диспергатор минеральных пигментов и наполнителей', 1.3),
        ('Обои под покраску флизелиновые однотонные цвет белый', 'Диспергатор минеральных пигментов и наполнителей', 1.3),
        ('Обои под покраску флизелиновые цвет белый', 'Диспергатор минеральных пигментов и наполнителей', 1.8),
        ('Стеклообои Рогожка белые', 'Диспергатор минеральных пигментов и наполнителей', 0.2),
        ('Стеклохолст', 'Диспергатор минеральных пигментов и наполнителей', 0.2),
        ('Флизелиновые обои Принт Вензель серые', 'Диспергатор минеральных пигментов и наполнителей', 0.25),
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.2),
        ('Обои под покраску флизелиновые однотонные цвет белый', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.2),
        ('Обои флизелиновые Эвелин светло-серые', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.5),
        ('Стеклообои Геометрические фигуры белые', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.2),
        ('Стеклохолст малярный Паутинка', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.25),
        ('Фотообои Тропики 290x260 см', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.5),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.5),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.7),
        ('Фотообои флизелиновые Горы 500x270 см', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 1),
        ('Фотообои флизелиновые Узор 300x270 см', 'Дисперсия анионно-стабилизированного стирол-акрилового сополимера', 0.5),
        ('Обои флизелиновые Лилия бежевые', 'Концентрат водоразбавляемой печатной краски', 2.55),
        ('Фотообои Тропики 290x260 см', 'Концентрат водоразбавляемой печатной краски', 2),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Концентрат водоразбавляемой печатной краски', 2),
        ('Фотообои флизелиновые Горы 500x270 см', 'Концентрат водоразбавляемой печатной краски', 1),
        ('Обои флизелиновые Эвелин светло-серые', 'Металлический пигмент', 0.45),
        ('Стеклообои Рогожка белые', 'Металлический пигмент', 0.3),
        ('Флизелиновые обои Принт Вензель серые', 'Металлический пигмент', 1),
        ('Обои бумажные Полосы цвет бежевый', 'Перламутровый пигмент', 1),
        ('Обои из природного материала Традиционный принт светло-коричневые', 'Перламутровый пигмент', 0.5),
        ('Стеклообои Средняя елка белые', 'Перламутровый пигмент', 0.35),
        ('Фотообои флизелиновые 3D Пейзаж 300x280 см', 'Перламутровый пигмент', 1.25),
        ('Обои под покраску Рисунок Штукатурка белые', 'Стирол-акриловая дисперсия для гидрофобных покрытий', 1),
        ('Обои под покраску флизелиновые Кирпичная стена', 'Стирол-акриловая дисперсия для гидрофобных покрытий', 1),
        ('Обои бумажные Полосы цвет бежевый', 'Стирол-акриловая дисперсия для производства обоев', 0.15),
        ('Обои под покраску флизелиновые однотонные цвет белый', 'Стирол-акриловая дисперсия для производства обоев', 1),
        ('Обои под покраску флизелиновые Рельеф', 'Стирол-акриловая дисперсия для производства обоев', 1.2),
        ('Обои под покраску флизелиновые цвет белый', 'Стирол-акриловая дисперсия для производства обоев', 1.2),
        ('Обои флизелиновые Лилия бежевые', 'Стирол-акриловая дисперсия для производства обоев', 1),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Стирол-акриловая дисперсия для производства обоев', 1.2),
        ('Фотообои флизелиновые Горы 500x270 см', 'Стирол-акриловая дисперсия для производства обоев', 0.33),
        ('Обои бумажные Полосы цвет бежевый', 'Сухой клей на основе ПВС', 0.5),
        ('Обои под покраску флизелиновые Кирпичная стена', 'Сухой клей на основе ПВС', 2.9),
        ('Обои под покраску флизелиновые цвет белый', 'Сухой клей на основе ПВС', 1.4),
        ('Обои флизелиновые Лилия бежевые', 'Сухой клей на основе ПВС', 1.7),
        ('Стеклохолст', 'Сухой клей на основе ПВС', 0.3),
        ('Флизелиновые обои Принт Вензель серые', 'Сухой клей на основе ПВС', 1),
        ('Обои под покраску флизелиновые однотонные цвет белый', 'Флизелин', 1.5),
        ('Обои под покраску флизелиновые Рельеф', 'Флизелин', 2.5),
        ('Обои под покраску флизелиновые цвет белый', 'Флизелин', 1.75),
        ('Обои флизелиновые Лилия бежевые', 'Флизелин', 1.85),
        ('Стеклообои Рогожка белые', 'Флизелин', 2.2),
        ('Стеклохолст', 'Флизелин', 1.3),
        ('Стеклохолст малярный Паутинка', 'Флизелин', 0.8),
        ('Обои под покраску флизелиновые Рельеф', 'Цветная пластизоль', 1.65),
        ('Фотообои Тропики 290x260 см', 'Цветная пластизоль', 1.25),
        ('Фотообои флизелиновые 3D Лес и горы 300x280 см', 'Цветная пластизоль', 1);

    IF EXISTS (
        SELECT p.name
        FROM products AS p
        JOIN seed_products AS s ON s.name = p.name
        GROUP BY p.name
        HAVING COUNT(*) > 1
    ) OR EXISTS (
        SELECT m.name
        FROM materials AS m
        JOIN seed_materials AS s ON s.name = m.name
        GROUP BY m.name
        HAVING COUNT(*) > 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'В базе есть повторяющиеся названия из таблиц импорта.';
    END IF;

    INSERT INTO product_types (name, coefficient)
    SELECT s.name, s.coefficient
    FROM seed_product_types AS s
    LEFT JOIN product_types AS t ON t.name = s.name
    WHERE t.id IS NULL
    ORDER BY s.source_order;

    INSERT INTO material_types (name, defect_rate)
    SELECT s.name, s.defect_rate
    FROM seed_material_types AS s
    LEFT JOIN material_types AS t ON t.name = s.name
    WHERE t.id IS NULL
    ORDER BY s.source_order;

    INSERT INTO products (product_type_id, name, article, min_partner_price, roll_width)
    SELECT t.id, s.name, s.article, s.min_partner_price, s.roll_width
    FROM seed_products AS s
    JOIN product_types AS t ON t.name = s.type_name
    LEFT JOIN products AS p ON p.name = s.name
    WHERE p.id IS NULL
    ORDER BY s.source_order;

    INSERT INTO materials (
        material_type_id, name, unit_price, stock_quantity,
        min_stock_quantity, package_quantity, unit_name
    )
    SELECT t.id, s.name, s.unit_price, s.stock_quantity,
           s.min_stock_quantity, s.package_quantity, s.unit_name
    FROM seed_materials AS s
    JOIN material_types AS t ON t.name = s.type_name
    LEFT JOIN materials AS m ON m.name = s.name
    WHERE m.id IS NULL
    ORDER BY s.source_order;

    INSERT INTO product_materials (product_id, material_id, quantity)
    SELECT p.id, m.id, s.quantity
    FROM seed_product_materials AS s
    JOIN products AS p ON p.name = s.product_name
    JOIN materials AS m ON m.name = s.material_name
    LEFT JOIN product_materials AS pm ON pm.product_id = p.id AND pm.material_id = m.id
    WHERE pm.product_id IS NULL;

    COMMIT;

    DROP TEMPORARY TABLE seed_product_types, seed_material_types,
        seed_products, seed_materials, seed_product_materials;
    DO RELEASE_LOCK('protopopovays_import');
END$$

DELIMITER ;

CALL seed_nash_dekor_exam();
DROP PROCEDURE seed_nash_dekor_exam;

SELECT
    product_type AS 'Тип продукции',
    product_name AS 'Наименование продукции',
    article AS 'Артикул',
    min_partner_price AS 'Минимальная стоимость для партнёра, руб.',
    roll_width AS 'Ширина рулона, м',
    material_cost AS 'Стоимость материалов, руб.'
FROM product_catalog
ORDER BY product_id;

-- Дополнение по Приложению 1. Данные прежней версии остаются в базе.
USE protopopovays;
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS partners (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    partner_type VARCHAR(60) NOT NULL,
    name VARCHAR(200) NOT NULL,
    tax_number VARCHAR(12) NOT NULL UNIQUE,
    legal_address VARCHAR(255) NOT NULL,
    director VARCHAR(150) NOT NULL,
    phone VARCHAR(32),
    email VARCHAR(254),
    logo_path VARCHAR(255),
    rating INT UNSIGNED NOT NULL DEFAULT 0
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS buyers (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    partner_id INT UNSIGNED NOT NULL,
    name VARCHAR(200) NOT NULL,
    phone VARCHAR(32),
    email VARCHAR(254),
    FOREIGN KEY (partner_id) REFERENCES partners (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS employees (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(150) NOT NULL,
    job_role ENUM('manager', 'foreman', 'worker', 'analyst', 'hr') NOT NULL,
    birth_date DATE,
    passport_details VARCHAR(100),
    bank_details VARCHAR(255),
    has_family BOOLEAN,
    health_note VARCHAR(255),
    access_card VARCHAR(50) UNIQUE
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS suppliers (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    supplier_type VARCHAR(60) NOT NULL,
    name VARCHAR(200) NOT NULL,
    tax_number VARCHAR(12) NOT NULL UNIQUE,
    phone VARCHAR(32),
    email VARCHAR(254)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS material_suppliers (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    supplier_id INT UNSIGNED NOT NULL,
    material_id INT UNSIGNED NOT NULL,
    UNIQUE (supplier_id, material_id),
    FOREIGN KEY (supplier_id) REFERENCES suppliers (id),
    FOREIGN KEY (material_id) REFERENCES materials (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS sales_points (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    partner_id INT UNSIGNED NOT NULL,
    name VARCHAR(200) NOT NULL,
    channel VARCHAR(60) NOT NULL,
    address VARCHAR(255),
    FOREIGN KEY (partner_id) REFERENCES partners (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS partner_sales (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    sales_point_id INT UNSIGNED NOT NULL,
    product_id INT UNSIGNED NOT NULL,
    sold_on DATE NOT NULL,
    quantity INT UNSIGNED NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(12, 2) NOT NULL CHECK (unit_price >= 0),
    FOREIGN KEY (sales_point_id) REFERENCES sales_points (id),
    FOREIGN KEY (product_id) REFERENCES products (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS partner_rating_history (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    partner_id INT UNSIGNED NOT NULL,
    previous_rating INT UNSIGNED NOT NULL,
    new_rating INT UNSIGNED NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (partner_id) REFERENCES partners (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS orders (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_number VARCHAR(30) NOT NULL UNIQUE,
    partner_id INT UNSIGNED NOT NULL,
    manager_id INT UNSIGNED NOT NULL,
    created_on DATE NOT NULL,
    status ENUM('draft', 'awaiting_deposit', 'production', 'ready', 'completed', 'cancelled') NOT NULL,
    deposit_paid_on DATE,
    paid_on DATE,
    delivery_method ENUM('delivery', 'pickup'),
    FOREIGN KEY (partner_id) REFERENCES partners (id),
    FOREIGN KEY (manager_id) REFERENCES employees (id),
    CHECK (deposit_paid_on IS NULL OR deposit_paid_on >= created_on),
    CHECK (paid_on IS NULL OR paid_on >= COALESCE(deposit_paid_on, created_on))
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS order_items (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_id INT UNSIGNED NOT NULL,
    product_id INT UNSIGNED NOT NULL,
    quantity INT UNSIGNED NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(12, 2) NOT NULL CHECK (unit_price >= 0),
    production_date DATE NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders (id),
    FOREIGN KEY (product_id) REFERENCES products (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS product_details (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    product_id INT UNSIGNED NOT NULL UNIQUE,
    description TEXT,
    image_path VARCHAR(255),
    package_length DECIMAL(8, 2) CHECK (package_length > 0),
    package_width DECIMAL(8, 2) CHECK (package_width > 0),
    package_height DECIMAL(8, 2) CHECK (package_height > 0),
    net_weight DECIMAL(8, 2) CHECK (net_weight > 0),
    gross_weight DECIMAL(8, 2),
    certificate_path VARCHAR(255),
    standard_number VARCHAR(60),
    production_minutes INT UNSIGNED CHECK (production_minutes > 0),
    workshop_number INT UNSIGNED CHECK (workshop_number > 0),
    workers_required INT UNSIGNED CHECK (workers_required > 0),
    FOREIGN KEY (product_id) REFERENCES products (id),
    CHECK (gross_weight IS NULL OR (gross_weight > 0 AND gross_weight >= COALESCE(net_weight, 0)))
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS material_details (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    material_id INT UNSIGNED NOT NULL UNIQUE,
    description TEXT,
    image_path VARCHAR(255),
    FOREIGN KEY (material_id) REFERENCES materials (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS product_price_history (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    product_id INT UNSIGNED NOT NULL,
    previous_price DECIMAL(12, 2) NOT NULL,
    new_price DECIMAL(12, 2) NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (product_id) REFERENCES products (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS production_batches (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    batch_number VARCHAR(30) NOT NULL UNIQUE,
    product_id INT UNSIGNED NOT NULL,
    foreman_id INT UNSIGNED NOT NULL,
    quantity INT UNSIGNED NOT NULL CHECK (quantity > 0),
    workshop_number INT UNSIGNED NOT NULL CHECK (workshop_number > 0),
    planned_on DATE NOT NULL,
    completed_on DATE,
    quality_status ENUM('waiting', 'accepted', 'rejected') NOT NULL,
    FOREIGN KEY (product_id) REFERENCES products (id),
    FOREIGN KEY (foreman_id) REFERENCES employees (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS material_movements (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    material_id INT UNSIGNED NOT NULL,
    movement_type ENUM('receipt', 'reserve', 'release', 'issue', 'writeoff') NOT NULL,
    quantity DECIMAL(12, 4) NOT NULL CHECK (quantity > 0),
    supplier_id INT UNSIGNED,
    batch_id INT UNSIGNED,
    quality_note VARCHAR(255),
    movement_on DATE NOT NULL,
    FOREIGN KEY (material_id) REFERENCES materials (id),
    FOREIGN KEY (supplier_id, material_id) REFERENCES material_suppliers (supplier_id, material_id),
    FOREIGN KEY (batch_id) REFERENCES production_batches (id),
    CHECK ((movement_type = 'receipt' AND supplier_id IS NOT NULL AND batch_id IS NULL)
        OR (movement_type <> 'receipt' AND supplier_id IS NULL))
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS product_movements (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    product_id INT UNSIGNED NOT NULL,
    movement_type ENUM('receipt', 'shipment') NOT NULL,
    quantity INT UNSIGNED NOT NULL CHECK (quantity > 0),
    movement_on DATE NOT NULL,
    FOREIGN KEY (product_id) REFERENCES products (id)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS equipment (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(150) NOT NULL,
    inventory_number VARCHAR(40) NOT NULL UNIQUE,
    workshop_number INT UNSIGNED NOT NULL CHECK (workshop_number > 0)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS equipment_permissions (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    employee_id INT UNSIGNED NOT NULL,
    equipment_id INT UNSIGNED NOT NULL,
    approved_on DATE NOT NULL,
    expires_on DATE,
    UNIQUE (employee_id, equipment_id, approved_on),
    FOREIGN KEY (employee_id) REFERENCES employees (id),
    FOREIGN KEY (equipment_id) REFERENCES equipment (id),
    CHECK (expires_on IS NULL OR expires_on >= approved_on)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS access_events (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    employee_id INT UNSIGNED NOT NULL,
    checkpoint VARCHAR(100) NOT NULL,
    direction ENUM('entry', 'exit') NOT NULL,
    recorded_at DATETIME NOT NULL,
    FOREIGN KEY (employee_id) REFERENCES employees (id)
) ENGINE = InnoDB;

CREATE OR REPLACE VIEW material_inventory AS
SELECT m.id, m.name, m.unit_name,
    m.stock_quantity + COALESCE(mv.physical_change, 0) AS on_hand,
    COALESCE(mv.reserved, 0) AS reserved,
    m.stock_quantity + COALESCE(mv.physical_change, 0) - COALESCE(mv.reserved, 0) AS available
FROM materials AS m
LEFT JOIN (
    SELECT material_id,
        SUM(CASE movement_type
            WHEN 'receipt' THEN quantity WHEN 'issue' THEN -quantity
            WHEN 'writeoff' THEN -quantity ELSE 0 END) AS physical_change,
        SUM(CASE movement_type
            WHEN 'reserve' THEN quantity WHEN 'release' THEN -quantity
            WHEN 'issue' THEN -quantity ELSE 0 END) AS reserved
    FROM material_movements
    GROUP BY material_id
) AS mv ON mv.material_id = m.id;

CREATE OR REPLACE VIEW product_inventory AS
SELECT p.id, p.name, COALESCE(mv.on_hand, 0) AS on_hand
FROM products AS p
LEFT JOIN (
    SELECT product_id, SUM(CASE movement_type WHEN 'receipt' THEN quantity ELSE -quantity END) AS on_hand
    FROM product_movements
    GROUP BY product_id
) AS mv ON mv.product_id = p.id;

DROP TRIGGER IF EXISTS log_partner_rating;
DROP TRIGGER IF EXISTS log_partner_price;

DELIMITER $$

CREATE TRIGGER log_partner_rating AFTER UPDATE ON partners FOR EACH ROW
BEGIN
    IF OLD.rating <> NEW.rating THEN
        INSERT INTO partner_rating_history (partner_id, previous_rating, new_rating)
        VALUES (NEW.id, OLD.rating, NEW.rating);
    END IF;
END$$

CREATE TRIGGER log_partner_price AFTER UPDATE ON products FOR EACH ROW
BEGIN
    IF OLD.min_partner_price <> NEW.min_partner_price THEN
        INSERT INTO product_price_history (product_id, previous_price, new_price)
        VALUES (NEW.id, OLD.min_partner_price, NEW.min_partner_price);
    END IF;
END$$

DELIMITER ;
