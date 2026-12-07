"""Generate a small, reproducible orders CSV with a few deliberately bad rows.

The bad rows (duplicate order_id, negative quantity, missing order_id,
unparseable date) exist so the Glue job's cleaning and rejected-rows output
have something to do.
"""
import csv
import random
from datetime import date, timedelta

random.seed(42)

PRODUCTS = [("laptop", 899.00), ("phone", 599.00), ("headphones", 79.90),
            ("monitor", 249.50), ("keyboard", 45.00), ("webcam", 59.99)]
COUNTRIES = ["ZA", "US", "GB", "DE", "KE"]

rows = []
start = date(2026, 1, 1)
for i in range(1, 301):
    product, price = random.choice(PRODUCTS)
    rows.append({
        "order_id": f"ORD-{i:05d}",
        "customer_id": f"C{random.randint(1, 60):03d}",
        "customer_email": f"customer{random.randint(1, 60):03d}@example.com",
        "country": random.choice(COUNTRIES),
        "product": product,
        "quantity": random.randint(1, 5),
        "unit_price": price,
        "order_date": (start + timedelta(days=random.randint(0, 180))).isoformat(),
    })

# Deliberately bad rows
rows.append(dict(rows[0]))                                   # duplicate order_id
rows.append({**rows[1], "order_id": "ORD-90001", "quantity": -2})   # negative quantity
rows.append({**rows[2], "order_id": ""})                     # missing order_id
rows.append({**rows[3], "order_id": "ORD-90002", "order_date": "not-a-date"})

random.shuffle(rows)

with open("data/sample_orders.csv", "w", newline="") as f:
    writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
    writer.writeheader()
    writer.writerows(rows)

print(f"wrote {len(rows)} rows to data/sample_orders.csv")
