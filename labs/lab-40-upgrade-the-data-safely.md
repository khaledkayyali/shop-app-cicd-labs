# Lab 40: Upgrade the data safely

**Session 14 · 35 minutes · GitHub Codespaces**

**Goal:** change the database of a running shop without breaking it. Take a backup and **prove** you can restore it, add a column in a way the running version does not notice (**expand**), release the feature that uses it with a **feature flag** on the idle colour, then break the shop on purpose with a bad migration and restore it from the backup while the customer is watching.

**Words you will need:** backup · restore · migration · backward compatible · expand / contract · feature flag · RPO · RTO

Start from the end of Lab 39: green (3.1) is live, blue (3.0) is idle, the stack is running.

## Step 1: A backup, before anything else (5 minutes)

Backups contain your data and never go to GitHub:

```bash
mkdir -p backups
printf "\nbackups/\n" >> .gitignore
```

Take the backup. The passwords are read **inside** the `db` container from its own environment, so you type none of them:

```bash
docker compose exec -T db sh -c \
  'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --databases "$MYSQL_DATABASE"' \
  > backups/shop-before-stock.sql
ls -lh backups
grep -c "INSERT INTO" backups/shop-before-stock.sql
grep -m1 "CREATE DATABASE" backups/shop-before-stock.sql
```

The file is a few KB of SQL: it can rebuild the whole `shop` database (`CREATE DATABASE`, `CREATE TABLE`, `INSERT`). `-T` lets the output flow from the container into your file.

## Step 2: A backup you never restored is not a backup (5 minutes)

Lose some data on purpose:

```bash
docker compose exec db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE" -e "DELETE FROM products WHERE name = \"Notebook\";"'
```

Refresh the shop: **Products (2)**, or one fewer than before. Now restore, and time it:

```bash
time docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < backups/shop-before-stock.sql
```

Refresh: the Notebook is back. Write down the `real` time: that is your **restore time**.

## Step 3: Expand: add, never break (5 minutes)

The shop wants to show "only 3 left" for products that are almost sold out. That needs a new column. Create `db/migrations/002-add-stock.sql`:

```sql
-- Lab 40, migration 002: EXPAND. Only adds; nothing that version 3.0 uses is changed or removed.
ALTER TABLE products ADD COLUMN stock INT NOT NULL DEFAULT 10;
UPDATE products SET stock = 3 WHERE name = 'Backpack';
```

Start the customer again in the second terminal (`./watch.sh`), then run the migration in the first:

```bash
docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"' < db/migrations/002-add-stock.sql
docker compose exec db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE" -e "SELECT * FROM products;"'
```

The table has a new `stock` column (Backpack 3, the others 10). In `watch.sh`, `failed=` did not move: version 3.1 asks only for `name, price`, so a **new** column does not disturb it.

**Question 108:** why did the running version keep working after the migration? Explain the words *expand* and *contract* with this example.

## Step 4: Release the feature with a flag (8 minutes)

The code that shows stock is already inside `shop-web:3.1`, switched off by `SHOW_STOCK` (look at `web.py`). Now that the column exists, release it to the **idle** colour, blue. In `compose.yaml` replace the `web-blue` service with:

```yaml
  # Lab 40: the next release goes to the idle colour. Same image, the stock feature switched on.
  web-blue:
    <<: *web
    image: shop-web:3.1
    environment:
      <<: *web-env
      SHOW_STOCK: "on"
```

```bash
docker compose up -d web-blue
docker compose exec proxy wget -qO- http://web-blue:8000/health
docker compose exec proxy wget -qO- http://web-blue:8000/ | grep -o 'Backpack[^<]*'
```

```text
{"status":"ok","version":"3.1"}
Backpack: 110.00 ILS (only 3 left)
```

Blue is ready, still with no customers. Release it: in `proxy/nginx.conf` make **blue** live and green idle, then

```bash
docker compose exec proxy nginx -t
docker compose exec proxy nginx -s reload
```

The shop shows **(only 3 left)** next to the Backpack, and `failed=` did not move. The release order was: database first (compatible), then code, then the flag.

## Step 5: Break it on purpose (8 minutes)

A developer wants to rename `price` to `unit_price`. First, a new backup (always one right before a migration):

```bash
docker compose exec -T db sh -c \
  'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --databases "$MYSQL_DATABASE"' \
  > backups/shop-before-rename.sql
```

Create `db/migrations/003-rename-price-WRONG.sql`:

```sql
-- Lab 40, migration 003: a BAD migration, on purpose. It renames a column the running app still reads.
ALTER TABLE products RENAME COLUMN price TO unit_price;
```

Keep `watch.sh` in view, then run it:

```bash
docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE"' < db/migrations/003-rename-price-WRONG.sql
```

Every line turns `HTTP 503`. The browser shows `Database error: Unknown column 'price' in 'field list'`. **Both** colours are broken: they share one database, so blue/green cannot save you from a database mistake.

Restore, as fast as you can:

```bash
docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < backups/shop-before-rename.sql
```

`watch.sh` is back to `HTTP 200`. Stop it with **Ctrl+C** and write down how much `failed=` went up during the outage.

**Question 109:** which versions broke, and why? Write the safe way to rename `price` to `unit_price` as three steps (expand, migrate, contract), saying which app version is running during each step.

**Question 110:** your restore took the time you measured in Step 2. If a customer had added a review or bought something between the backup and the restore, what would happen to it? Explain **RPO** (how much data you may lose) and **RTO** (how long you may be down) with your numbers. Why must restores be practised?

## Step 6: Save and stop (4 minutes)

```bash
git status
git add .gitignore db/migrations/002-add-stock.sql compose.yaml proxy/nginx.conf
git commit -m "Expand migration for stock, stock feature released on blue"
git push
```

`backups/` and `003-rename-price-WRONG.sql` stay out of Git. Homework 14 continues with this stack, so stop it **without** `-v` (that would delete the data):

```bash
docker compose down
```

Then stop your codespace.

## Common problems

| Message | What to do |
|---|---|
| `the input device is not a TTY` | add `-T` after `exec` when you use `<` or `>` |
| `mysqldump: Got error: 1045: Access denied` | the `'…'` quotes are missing, so `$MYSQL_ROOT_PASSWORD` was read by your shell, not inside the container |
| `Duplicate column name 'stock'` | migration 002 already ran: fine, go on |
| page shows `Unknown column 'stock'` | `SHOW_STOCK` is on but migration 002 did not run: run Step 3 |
| restore prints nothing and the shop is still broken | restore the file taken **right before** the bad migration, and check its size is not 0 |

## Done when

You restored a backup, added a column with zero failed requests, released the stock feature on blue, broke the shop with a rename and brought it back from the backup, and you can answer Questions 108 to 110.

## Submit in Google Classroom

Your answers to Questions 108 to 110, your restore time from Step 2, and the `failed=` numbers from Steps 3, 4 and 5.

---

Previous: [Lab 39](lab-39-release-without-downtime.md) · Next: [Homework 14](homework-14.md) · [All labs](../README.md)
