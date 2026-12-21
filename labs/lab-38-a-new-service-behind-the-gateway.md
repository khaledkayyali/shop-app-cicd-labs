# Lab 38: A new service behind the gateway

**Session 14 · 35 minutes · GitHub Codespaces**

**Goal:** modernize shop-app the way real companies do it: keep the old app (the **monolith**) running, build the new feature as a separate **service** with its own code, image and data, and put a **gateway** in front that sends each address to the right place. Then stop the new service and prove the shop keeps working.

**Words you will need:** monolith · service · gateway (reverse proxy) · strangler fig · path routing · graceful degradation · timeout

Open your codespace on `shop-app` (with `web.py`, `Dockerfile`, `.dockerignore`, `compose.yaml`, `.env` and `db/init.sql` from Session 13) and log in to Docker Hub. Nothing in this lab uses AWS.

```text
                       ┌──────────────────────────────┐
 browser ── :8080 ──►  │ proxy (nginx, the gateway)   │
                       └──────┬───────────────┬───────┘
                 /api/reviews │               │ everything else
                              ▼               ▼
                    ┌──────────────┐   ┌──────────────┐
                    │ reviews (NEW)│◄──│ web (old app)│
                    └──────┬───────┘   └──────┬───────┘
                           ▼                  ▼
                    reviewsdata (SQLite)   db (MySQL)
```

## Step 1: The new service (8 minutes)

A new feature, customer reviews, is **not** added to `web.py`. It gets its own small service. Create a folder `reviews` with three files.

`reviews/app.py`:

```python
"""reviews: a small service with its own code, its own image and its own data."""
import os
import sqlite3

from flask import Flask, jsonify, request

app = Flask(__name__)

# The service owns its data: a SQLite file in its own volume, not a table in shop-app's MySQL
DB_FILE = os.environ.get("REVIEWS_DB", "/data/reviews.db")


def connect():
    connection = sqlite3.connect(DB_FILE)
    connection.row_factory = sqlite3.Row
    connection.execute(
        "CREATE TABLE IF NOT EXISTS reviews ("
        " id INTEGER PRIMARY KEY AUTOINCREMENT,"
        " product TEXT NOT NULL, stars INTEGER NOT NULL, text TEXT NOT NULL)"
    )
    return connection


@app.get("/api/reviews")
def list_reviews():
    with connect() as connection:
        rows = connection.execute("SELECT product, stars, text FROM reviews ORDER BY id DESC").fetchall()
    return jsonify([dict(row) for row in rows])


@app.post("/api/reviews")
def add_review():
    data = request.get_json(silent=True) or {}
    product = str(data.get("product", "")).strip()
    text = str(data.get("text", "")).strip()
    try:
        stars = int(data.get("stars", 0))
    except (TypeError, ValueError):
        stars = 0
    if not product or not text or not 1 <= stars <= 5:
        return jsonify(error="send product, text and stars from 1 to 5"), 400
    with connect() as connection:
        connection.execute(
            "INSERT INTO reviews (product, stars, text) VALUES (?, ?, ?)", (product, stars, text)
        )
    return jsonify(product=product, stars=stars, text=text), 201


@app.get("/health")
def health():
    return jsonify(status="ok", service="reviews")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8001")))
```

`reviews/requirements.txt`:

```text
Flask==3.1.2
gunicorn==23.0.0
```

`reviews/Dockerfile` (the Session 13 recipe: slim, dependencies first, not root):

```dockerfile
# Session 14, Lab 38: the reviews service has its own image, built the Session 13 way.
FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
# /data holds the SQLite file; the user app must own it before the volume is mounted
RUN useradd --create-home --uid 10001 app && mkdir /data && chown app /data
USER app
EXPOSE 8001
CMD ["gunicorn", "--bind", "0.0.0.0:8001", "--workers", "2", "--access-logfile", "-", "app:app"]
```

## Step 2: The old app learns to ask (5 minutes)

Replace `web.py` with this version. Read the two new parts: `get_reviews()` asks the reviews service **with a 1-second timeout** and gives up quietly, and `SHOW_STOCK` is a feature that ships switched **off** (Lab 40 switches it on).

```python
"""shop-app web, Session 14: products from MySQL, reviews from the reviews service."""
import json
import os
import socket
import urllib.request

import pymysql
from flask import Flask, jsonify

import config

app = Flask(__name__)

# Every setting comes from the environment (twelve-factor: config); config.py is the fallback
STORE_NAME = os.environ.get("STORE_NAME", config.STORE_NAME)
CURRENCY = os.environ.get("CURRENCY", config.CURRENCY)
APP_VERSION = os.environ.get("APP_VERSION", "dev")
DB_HOST = os.environ.get("DB_HOST")  # the database's name on the Docker network, e.g. "db"
REVIEWS_URL = os.environ.get("REVIEWS_URL")  # e.g. http://reviews:8001
# A feature flag: the stock code ships switched off, and is switched on after the database is ready
SHOW_STOCK = os.environ.get("SHOW_STOCK", "off") == "on"

# Lab 39: change this line, then build version 3.1
TAGLINE = "Fast delivery to every city."


def get_products():
    """Return the products from the database, or None when no database is configured."""
    if not DB_HOST:
        return None
    columns = "name, price, stock" if SHOW_STOCK else "name, price"
    connection = pymysql.connect(
        host=DB_HOST,
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ["DB_NAME"],
        cursorclass=pymysql.cursors.DictCursor,
        connect_timeout=3,
    )
    with connection:
        with connection.cursor() as cursor:
            cursor.execute(f"SELECT {columns} FROM products ORDER BY id")
            return cursor.fetchall()


def get_reviews():
    """Ask the reviews service. If it is slow or down, return None: the shop must still work."""
    if not REVIEWS_URL:
        return None
    try:
        with urllib.request.urlopen(f"{REVIEWS_URL}/api/reviews", timeout=1) as response:
            return json.load(response)
    except (OSError, ValueError):
        return None


def product_line(product):
    line = f"{product['name']}: {product['price']} {CURRENCY}"
    if SHOW_STOCK and product["stock"] <= 5:
        line += f" (only {product['stock']} left)"
    return f"<li>{line}</li>"


@app.get("/")
def home():
    page = (
        f"<h1>Welcome to {STORE_NAME}</h1>"
        f"<p>{TAGLINE}</p>"
        f"<p>Served by container {socket.gethostname()} · version {APP_VERSION}</p>"
    )
    try:
        products = get_products()
    except pymysql.MySQLError as error:
        return page + f"<p>Database error: {error.args[-1]}</p>", 503
    if products is None:
        page += "<p>No database configured (DB_HOST is not set).</p>"
    else:
        rows = "".join(product_line(p) for p in products)
        page += f"<h2>Products ({len(products)})</h2><ul>{rows}</ul>"

    reviews = get_reviews()
    if reviews is None:
        page += "<h2>Reviews</h2><p>Reviews are not available right now.</p>"
    else:
        items = "".join(f"<li>{r['stars']}/5 for {r['product']}: {r['text']}</li>" for r in reviews)
        page += f"<h2>Reviews ({len(reviews)})</h2><ul>{items}</ul>"
    return page


@app.get("/health")
def health():
    return jsonify(status="ok", version=APP_VERSION)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
```

Add these lines to the end of `.dockerignore`, so the web image does not carry the other services, the proxy or database backups:

```text
reviews/
proxy/
backups/
*.sql
watch.sh
```

## Step 3: The gateway (5 minutes)

Create `proxy/nginx.conf` (if you did Homework 13 Part B, replace the old one):

```nginx
# Lab 38: nginx is the gateway. One address for the user, many services behind it.
server {
    listen 80;

    # New feature, new service: /api/reviews goes to the reviews service
    location /api/reviews {
        proxy_pass http://reviews:8001;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }

    # Everything else still goes to the old app (the monolith)
    location / {
        proxy_pass http://web:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

Replace `compose.yaml` with this version. New: the `reviews` service with its own volume, the gateway mounts the **whole** `proxy` folder, and `web` gets a version and a fixed image name.

```yaml
# Session 14, Lab 38: the gateway, the old app, a new service and the database.
# proxy (gateway) -> web (monolith) and reviews (new service) -> db / reviewsdata
services:
  proxy:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    volumes:
      # the whole folder, so that edits to nginx.conf are always seen inside
      - ./proxy:/etc/nginx/conf.d:ro
    depends_on:
      - web
      - reviews
    restart: unless-stopped

  web:
    build:
      context: .
      args:
        APP_VERSION: "3.0"
    image: shop-web:3.0
    expose:
      - "8000"
    environment:
      STORE_NAME: ${STORE_NAME}
      DB_HOST: db
      DB_NAME: ${DB_NAME}
      DB_USER: ${DB_USER}
      DB_PASSWORD: ${DB_PASSWORD}
      REVIEWS_URL: http://reviews:8001
    depends_on:
      db:
        condition: service_healthy
    restart: unless-stopped

  reviews:
    build: ./reviews
    image: shop-reviews:1.0
    expose:
      - "8001"
    volumes:
      - reviewsdata:/data
    restart: unless-stopped

  db:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME}
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD: ${DB_PASSWORD}
    volumes:
      - dbdata:/var/lib/mysql
      - ./db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    healthcheck:
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -u root -p$$MYSQL_ROOT_PASSWORD --silent"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 30s
    restart: unless-stopped

volumes:
  dbdata:
  reviewsdata:
```

Start everything:

```bash
docker compose up -d --build --remove-orphans
docker compose ps
```

All four services are `Up`, and `db` is `healthy`. Only `proxy` has a published port (`0.0.0.0:8080->80/tcp`).

Open port **8080** in the **PORTS** tab. You see the products, `version 3.0`, and `Reviews (0)`.

## Step 4: Use the new service through the gateway (5 minutes)

```bash
curl -s localhost:8080/api/reviews
curl -s -X POST localhost:8080/api/reviews \
  -H "Content-Type: application/json" \
  -d '{"product": "Backpack", "stars": 5, "text": "Strong and light"}'
curl -s -X POST localhost:8080/api/reviews \
  -H "Content-Type: application/json" \
  -d '{"product": "Coffee mug", "stars": 4, "text": "Keeps the coffee hot"}'
curl -s localhost:8080/api/reviews
```

The first call returns `[]`, the last returns both reviews. Refresh the shop page: **Reviews (2)**.

Send a bad review and read the answer:

```bash
curl -s -w ' HTTP %{http_code}\n' -X POST localhost:8080/api/reviews \
  -H "Content-Type: application/json" -d '{"product": "Mug", "stars": 9, "text": "x"}'
```

```text
{"error":"send product, text and stars from 1 to 5"}
 HTTP 400
```

One address (`:8080`) for the user; behind it, nginx sends `/api/reviews` to one service and everything else to another. The user never knows how many services there are.

## Step 5: Stop the new service (5 minutes)

```bash
docker compose stop reviews
curl -s -o /dev/null -w 'shop page: HTTP %{http_code}\n' localhost:8080/
curl -s -o /dev/null -w 'reviews API: HTTP %{http_code}\n' localhost:8080/api/reviews
```

```text
shop page: HTTP 200
reviews API: HTTP 502
```

Refresh the browser: products are there, and the reviews part says *Reviews are not available right now.* One service failed; the shop did not.

Start it again:

```bash
docker compose start reviews
curl -s localhost:8080/api/reviews
```

Both reviews are back: they live in the `reviewsdata` volume, not in the container. (If `/api/reviews` still answers 502 after a few seconds, reload the gateway: `docker compose exec proxy nginx -s reload`. nginx looks up service names when it starts; Lab 39 explains why that matters.)

**Question 102:** why did the shop page still answer 200 while `reviews` was stopped? Look at `get_reviews()`: what would happen to every page if it had no `timeout` and no `try`/`except`?

## Step 6: Each service owns its things (2 minutes)

```bash
docker images | grep shop-
docker volume ls
docker compose exec reviews ls -l /data
```

Two images (`shop-web:3.0`, `shop-reviews:1.0`), two data stores (`…_dbdata` for MySQL, `…_reviewsdata` for the reviews file). Each service can be built, released and restarted without the other.

**Question 103:** this way of modernizing is called the **strangler fig** pattern. In your own words: what stayed in the old app, what moved out, and what job does the gateway do? Where would the *next* new feature (for example, orders) go?

**Question 104:** `reviews` keeps its data in its own SQLite file instead of a new table in MySQL. Give one advantage and one cost of each service owning its data.

## Step 7: Save your work

```bash
git status
git add reviews web.py .dockerignore proxy/nginx.conf compose.yaml
git commit -m "Reviews as a separate service behind an nginx gateway"
git push
```

`.env` must not appear in `git status`. Leave the stack running for Lab 39.

## Common problems

| Message | What to do |
|---|---|
| `host not found in upstream "reviews"` in `docker compose logs proxy` | `reviews` is not running or misspelled in `compose.yaml`: `docker compose up -d` |
| `unable to open database file` in `docker compose logs reviews` | the `/data` line in `reviews/Dockerfile` is missing: fix it, then `docker compose down`, remove the volume whose name ends in `_reviewsdata` (`docker volume ls`, `docker volume rm …`), `docker compose up -d --build` |
| page shows `version dev` | `compose.yaml` has no `args: APP_VERSION`: `docker compose up -d --build` after fixing |
| `Reviews are not available` although `reviews` is up | `REVIEWS_URL` missing or wrong in `web`'s environment |
| `404` on `/api/reviews` | the `location /api/reviews` block is missing in `proxy/nginx.conf`: fix, then `docker compose exec proxy nginx -s reload` |

## Done when

The shop page shows products and two reviews through port 8080, the shop still works with `reviews` stopped, and you can answer Questions 102 to 104.

## Submit in Google Classroom

Your answers to Questions 102 to 104, and the output of the two `curl -w` commands in Step 5.

---

Previous: [Homework 13](homework-13.md) · Next: [Lab 39](lab-39-release-without-downtime.md) · [All labs](../README.md)
