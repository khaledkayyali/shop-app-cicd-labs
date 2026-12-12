# Lab 36: shop-app and its database with Docker Compose

**Session 13 · 40 minutes · GitHub Codespaces**

**Goal:** describe shop-app and a MySQL database in one file, start both with one command, see the web app wait until the database is healthy, keep the data in a volume, and add a third service yourself.

**Words you will need:** Docker Compose · `compose.yaml` · service · `.env` · `depends_on` · healthcheck · `docker compose up` / `down`

Open your codespace on `shop-app` (with `web.py`, `requirements.txt` and `Dockerfile` from Lab 33) and log in to Docker Hub.

## Step 1: shop-app reads its products from a database

Replace `web.py` with this version. It shows the products from MySQL when `DB_HOST` is set, and still works without a database:

```python
"""shop-app web, Session 13: reads its products from MySQL when DB_HOST is set."""
import os
import socket

import pymysql
from flask import Flask, jsonify

import config

app = Flask(__name__)

# Every setting comes from the environment (twelve-factor: config); config.py is the fallback
STORE_NAME = os.environ.get("STORE_NAME", config.STORE_NAME)
CURRENCY = os.environ.get("CURRENCY", config.CURRENCY)
APP_VERSION = os.environ.get("APP_VERSION", "dev")
DB_HOST = os.environ.get("DB_HOST")  # the database's name on the Docker network, e.g. "db"


def get_products():
    """Return the products from the database, or None when no database is configured."""
    if not DB_HOST:
        return None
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
            cursor.execute("SELECT name, price FROM products ORDER BY id")
            return cursor.fetchall()


@app.get("/")
def home():
    page = (
        f"<h1>Welcome to {STORE_NAME}</h1>"
        f"<p>Served by container {socket.gethostname()} · version {APP_VERSION}</p>"
    )
    try:
        products = get_products()
    except pymysql.MySQLError as error:
        return page + f"<p>Database error: {error.args[-1]}</p>", 503
    if products is None:
        return page + "<p>No database configured (DB_HOST is not set).</p>"
    rows = "".join(f"<li>{p['name']}: {p['price']} {CURRENCY}</li>" for p in products)
    return page + f"<h2>Products ({len(products)})</h2><ul>{rows}</ul>"


@app.get("/health")
def health():
    return jsonify(status="ok")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
```

`requirements.txt` gets three new lines (PyMySQL talks to MySQL, `cryptography` is needed for MySQL 8's password method, gunicorn is for Lab 37):

```text
Flask==3.1.2
gunicorn==23.0.0
PyMySQL==1.1.2
cryptography==46.0.3
```

Create the folder `db` and in it `db/init.sql`. MySQL runs it **once**, the first time it starts with an empty volume:

```sql
-- Runs once, the first time the database starts with an empty volume.
CREATE TABLE IF NOT EXISTS products (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price DECIMAL(8, 2) NOT NULL
);

INSERT INTO products (name, price) VALUES
    ('Coffee mug', 35.00),
    ('Notebook', 22.50),
    ('Backpack', 110.00);
```

## Step 2: Passwords go in `.env`, never in Git

Create `.env.example` (this one **is** committed, as a template):

```text
# Copy to .env and change the passwords: cp .env.example .env
STORE_NAME=Shop App
DB_NAME=shop
DB_USER=shop
DB_PASSWORD=change-me-app
DB_ROOT_PASSWORD=change-me-root
```

```bash
cp .env.example .env
```

Open `.env` and change both passwords to something of your own. Then check that Git ignores it:

```bash
git status
```

`.env` must **not** be listed. If it is, add a line `.env` to `.gitignore`.

## Step 3: `compose.yaml`

Create `compose.yaml` next to the `Dockerfile`:

```yaml
# shop-app with its database: two services, one network, one volume.
services:
  web:
    build: .                       # build the image from the Dockerfile here
    ports:
      - "8000:8000"
    environment:
      STORE_NAME: ${STORE_NAME}    # ${…} is read from .env
      APP_VERSION: "2.0"
      DB_HOST: db                  # the service name is the host name
      DB_NAME: ${DB_NAME}
      DB_USER: ${DB_USER}
      DB_PASSWORD: ${DB_PASSWORD}
    depends_on:
      db:
        condition: service_healthy # start web only when db answers
    restart: unless-stopped

  db:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME}
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD: ${DB_PASSWORD}
    volumes:
      - dbdata:/var/lib/mysql                                     # named volume: the data
      - ./db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro     # bind mount: the first data
    healthcheck:
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -u root -p$$MYSQL_ROOT_PASSWORD --silent"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 30s
    restart: unless-stopped

volumes:
  dbdata:
```

No network is written: Compose creates one network for the project (`shop-app_default`), and both services join it, so `web` finds `db` by name, as in Lab 35.

Check the file. Compose prints it with every `${…}` filled in:

```bash
docker compose config
```

It shows your passwords in clear text: never paste this output anywhere.

## Step 4: Up

```bash
docker compose up -d --build
```

Watch the end of the output. Compose builds the `web` image, starts `db`, and then **waits**:

```text
 ✔ Network shop-app_default    Created
 ✔ Volume shop-app_dbdata      Created
 ✔ Container shop-app-db-1     Healthy
 ✔ Container shop-app-web-1    Started
```

While it waits, the `db` line says `Waiting`; it turns `Healthy` after 20 to 60 seconds, and only then is `web` started. Then:

```bash
docker compose ps
docker compose logs db | tail -5
```

`db` shows `Up … (healthy)`. Open port **8000**: "Products (3)" with the mug, the notebook and the backpack.

**Question 96:** what does `condition: service_healthy` add, compared with only `depends_on: [db]`? What could the page show without it, in the first 30 seconds? Which line of the `up` output showed the waiting?

## Step 5: Change the data, then down and up

Add a product from inside the database container:

```bash
docker compose exec db sh -c 'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE"'
```

At the `mysql>` prompt:

```sql
INSERT INTO products (name, price) VALUES ('Water bottle', 45.00);
exit
```

Refresh the page: **Products (4)**. Now stop and remove everything, and start again:

```bash
docker compose down
docker compose up -d
```

When the command returns, refresh: still **4** products. Now with `-v`:

```bash
docker compose down -v
docker compose up -d
```

This time the wait is longer (MySQL builds a new database). Refresh: **3** products again.

**Question 97:** what did `down` remove, and what did `down -v` remove in addition? Why did `init.sql` run again only after `down -v`?

## Step 6: Add a service yourself

Add **Adminer**, a small web tool to look inside databases. Under `services:` in `compose.yaml`, at the same indentation as `web` and `db`, add:

```yaml
  adminer:
    image: adminer:4.8.1
    ports:
      - "8081:8080"
    depends_on:
      - db
```

```bash
docker compose up -d
```

Compose starts only what is new. Open port **8081**. Log in with System **MySQL**, Server **db**, your `DB_USER` and `DB_PASSWORD`, database `shop`. Click **products**, then **Select data**.

**Question 98:** what did you type as **Server**, and why does that name work from inside the Adminer container but not from your browser?

## Step 7: Save your work

```bash
git status
git add web.py requirements.txt compose.yaml .env.example db/init.sql
git commit -m "shop-app and MySQL with Docker Compose"
git push
```

`git status` must never show `.env` as a file to add. Keep the containers running: Lab 37 continues here.

## Common problems

| Message | What to do |
|---|---|
| `WARN The "DB_PASSWORD" variable is not set` | `.env` is missing or is not next to `compose.yaml`: `cp .env.example .env`. |
| `dependency failed to start: container … is unhealthy` | `docker compose logs db`. Often a wrong password after you changed `.env`: the volume keeps the first one. `docker compose down -v`, then up. |
| Page: `Database error: Unknown database 'shop'` or `Table 'shop.products' doesn't exist` | `init.sql` did not run: wrong path in `volumes`, or the volume existed before. `docker compose down -v`, then up. |
| `cryptography package is required for sha256_password or caching_sha2_password` | `cryptography` is missing in `requirements.txt`; then `docker compose up -d --build`. |
| `yaml: line …: did not find expected key` | Indentation: spaces only, two per level, `adminer:` exactly under `db:`. |
| Port 8000 shows an old page | You did not rebuild: `docker compose up -d --build`. |

## Done when

`docker compose ps` shows `web`, `db` (healthy) and `adminer`; the page lists the products from MySQL; you saw what `down` and `down -v` do; your files are on GitHub without `.env`; and you can answer Questions 96 to 98.

## Submit in Google Classroom

Your answers to Questions 96 to 98, your `compose.yaml`, and the output of `docker compose ps`.

---

Previous: [Lab 35](lab-35-volumes-and-networks.md) · Next: [Lab 37](lab-37-small-and-safe-images.md) · [All labs](../README.md)
