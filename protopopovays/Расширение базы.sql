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
