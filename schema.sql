-- Fixture for the SQL correctness benchmark.
--
-- Every row here exists to make a specific failure mode observable. The dataset is
-- deliberately tiny: a trap that needs a million rows to show up is a trap you cannot
-- reason about, and one that fires on twelve rows is one you can check by hand.
--
-- Design notes worth knowing before reading the cases:
--   * order 1001 has three items and two payments, so any query joining both tables
--     multiplies rows six ways.
--   * blocked_customers contains a NULL. This is the whole of case 02.
--   * products.cost is NULL for one row, so COUNT(*) and COUNT(cost) disagree.
--   * two orders share 2026-01-15, so window frames that default to RANGE collapse them.
--   * order 1006 falls on 2026-01-31 at 14:20, after midnight of the closing bound.
--   * customer 5 has never ordered, which only a genuine outer join preserves.

PRAGMA foreign_keys = ON;

CREATE TABLE customers (
    customer_id  INTEGER PRIMARY KEY,
    name         TEXT    NOT NULL,
    city         TEXT    NOT NULL,
    signup_date  TEXT    NOT NULL
);

CREATE TABLE products (
    product_id   INTEGER PRIMARY KEY,
    category     TEXT    NOT NULL,
    cost         REAL             -- nullable on purpose
);

CREATE TABLE orders (
    order_id     INTEGER PRIMARY KEY,
    customer_id  INTEGER NOT NULL REFERENCES customers(customer_id),
    order_ts     TEXT    NOT NULL,  -- ISO timestamp, not a bare date
    status       TEXT    NOT NULL   -- delivered | cancelled | pending
);

CREATE TABLE order_items (
    order_item_id INTEGER PRIMARY KEY,
    order_id      INTEGER NOT NULL REFERENCES orders(order_id),
    product_id    INTEGER NOT NULL REFERENCES products(product_id),
    quantity      INTEGER NOT NULL,
    unit_price    REAL    NOT NULL
);

CREATE TABLE payments (
    payment_id   INTEGER PRIMARY KEY,
    order_id     INTEGER NOT NULL REFERENCES orders(order_id),
    amount       REAL    NOT NULL,
    method       TEXT    NOT NULL
);

-- A deny-list with a NULL in it. Real systems grow these by accident: an import
-- with a missing key, a left join that produced no match, a manual insert.
CREATE TABLE blocked_customers (
    customer_id  INTEGER
);

INSERT INTO customers (customer_id, name, city, signup_date) VALUES
    (1, 'Aziza',  'Tashkent', '2025-11-02'),
    (2, 'Bekzod', 'Samarkand','2025-11-14'),
    (3, 'Dilnoza','Tashkent', '2025-12-01'),
    (4, 'Eldor',  'Bukhara',  '2025-12-20'),
    (5, 'Feruza', 'Tashkent', '2026-01-05');   -- never orders

INSERT INTO products (product_id, category, cost) VALUES
    (10, 'keyboard', 12.00),
    (11, 'monitor',  95.00),
    (12, 'cable',     1.50),
    (13, 'dock',      NULL);                   -- cost unknown

INSERT INTO orders (order_id, customer_id, order_ts, status) VALUES
    (1001, 1, '2026-01-10 09:00:00', 'delivered'),
    (1002, 2, '2026-01-15 11:30:00', 'delivered'),
    (1003, 3, '2026-01-15 16:45:00', 'delivered'),  -- ties with 1002 on the date
    (1004, 1, '2026-01-22 08:15:00', 'cancelled'),
    (1005, 4, '2026-01-28 19:05:00', 'delivered'),
    (1006, 2, '2026-01-31 14:20:00', 'delivered'),  -- after midnight on the bound
    (1007, 3, '2026-02-03 10:00:00', 'pending');

INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price) VALUES
    (1, 1001, 10, 2, 20.00),
    (2, 1001, 12, 3,  3.00),
    (3, 1001, 11, 1,150.00),
    (4, 1002, 11, 1,150.00),
    (5, 1003, 10, 1, 20.00),
    (6, 1004, 12, 5,  3.00),
    (7, 1005, 13, 2, 60.00),
    (8, 1006, 10, 1, 20.00),
    (9, 1006, 12, 2,  3.00),
    (10,1007, 11, 1,150.00);

INSERT INTO payments (payment_id, order_id, amount, method) VALUES
    (1, 1001, 100.00, 'card'),      -- order 1001 paid in two unequal instalments
    (2, 1001,  99.00, 'card'),
    (3, 1002,  75.00, 'card'),      -- order 1002 paid in two EQUAL instalments,
    (4, 1002,  75.00, 'card'),      -- which is what breaks SUM(DISTINCT ...)
    (5, 1003,  20.00, 'cash'),
    (6, 1005, 120.00, 'card'),
    (7, 1006,  26.00, 'cash');
    -- 1004 cancelled, 1007 pending: neither has a payment row

INSERT INTO blocked_customers (customer_id) VALUES
    (4),
    (NULL);                        -- the entire point of case 02
