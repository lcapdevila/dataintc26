-- Base de origen OLTP: Maven Fuzzy Factory (ecommerce de juguetes).
-- La ejecuta mysql/init/01_load_data.sh una sola vez, con el volumen vacío.
-- Los CSV se montan en /import (ver mysql/setup_mysql.sh) y se leen con LOAD DATA
-- LOCAL, así el montaje queda en solo lectura. En los CSV los nulos
-- vienen como el texto 'NULL'.

CREATE DATABASE IF NOT EXISTS maven_fuzzy_factory;
USE maven_fuzzy_factory;

CREATE TABLE products (
    product_id      BIGINT UNSIGNED NOT NULL,
    created_at      DATETIME        NOT NULL,
    product_name    VARCHAR(50)     NOT NULL,
    PRIMARY KEY (product_id)
);

CREATE TABLE website_sessions (
    website_session_id  BIGINT UNSIGNED NOT NULL,
    created_at          DATETIME        NOT NULL,
    user_id             BIGINT UNSIGNED NOT NULL,
    is_repeat_session   SMALLINT        NOT NULL,
    utm_source          VARCHAR(12),
    utm_campaign        VARCHAR(20),
    utm_content         VARCHAR(15),
    device_type         VARCHAR(15),
    http_referer        VARCHAR(30),
    PRIMARY KEY (website_session_id),
    KEY idx_sessions_created_at (created_at)
);

CREATE TABLE website_pageviews (
    website_pageview_id BIGINT UNSIGNED NOT NULL,
    created_at          DATETIME        NOT NULL,
    website_session_id  BIGINT UNSIGNED NOT NULL,
    pageview_url        VARCHAR(50)     NOT NULL,
    PRIMARY KEY (website_pageview_id),
    KEY idx_pageviews_session (website_session_id)
);

CREATE TABLE orders (
    order_id            BIGINT UNSIGNED NOT NULL,
    created_at          DATETIME        NOT NULL,
    website_session_id  BIGINT UNSIGNED NOT NULL,
    user_id             BIGINT UNSIGNED NOT NULL,
    primary_product_id  SMALLINT        NOT NULL,
    items_purchased     SMALLINT        NOT NULL,
    price_usd           DECIMAL(6,2)    NOT NULL,
    cogs_usd            DECIMAL(6,2)    NOT NULL,
    PRIMARY KEY (order_id),
    KEY idx_orders_session (website_session_id)
);

CREATE TABLE order_items (
    order_item_id       BIGINT UNSIGNED NOT NULL,
    created_at          DATETIME        NOT NULL,
    order_id            BIGINT UNSIGNED NOT NULL,
    product_id          SMALLINT        NOT NULL,
    is_primary_item     SMALLINT        NOT NULL,
    price_usd           DECIMAL(6,2)    NOT NULL,
    cogs_usd            DECIMAL(6,2)    NOT NULL,
    PRIMARY KEY (order_item_id),
    KEY idx_order_items_order (order_id)
);

CREATE TABLE order_item_refunds (
    order_item_refund_id BIGINT UNSIGNED NOT NULL,
    created_at           DATETIME        NOT NULL,
    order_item_id        BIGINT UNSIGNED NOT NULL,
    order_id             BIGINT UNSIGNED NOT NULL,
    refund_amount_usd    DECIMAL(6,2)    NOT NULL,
    PRIMARY KEY (order_item_refund_id)
);

LOAD DATA LOCAL INFILE '/import/products.csv' INTO TABLE products
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES;

LOAD DATA LOCAL INFILE '/import/website_sessions.csv' INTO TABLE website_sessions
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES
    (website_session_id, created_at, user_id, is_repeat_session,
     @utm_source, @utm_campaign, @utm_content, device_type, @http_referer)
    SET utm_source   = NULLIF(@utm_source, 'NULL'),
        utm_campaign = NULLIF(@utm_campaign, 'NULL'),
        utm_content  = NULLIF(@utm_content, 'NULL'),
        http_referer = NULLIF(@http_referer, 'NULL');

LOAD DATA LOCAL INFILE '/import/website_pageviews.csv' INTO TABLE website_pageviews
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES;

LOAD DATA LOCAL INFILE '/import/orders.csv' INTO TABLE orders
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES;

LOAD DATA LOCAL INFILE '/import/order_items.csv' INTO TABLE order_items
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES;

LOAD DATA LOCAL INFILE '/import/order_item_refunds.csv' INTO TABLE order_item_refunds
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n'
    IGNORE 1 LINES;
