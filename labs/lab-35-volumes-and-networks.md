# Lab 35: Volumes and networks

**Session 13 · 35 minutes · GitHub Codespaces**

**Goal:** keep a database's data alive when its container is deleted, edit a web page on your disk and see it live in a container, and let two containers find each other by name on their own private network.

**Words you will need:** volume · named volume · bind mount · network · bridge · Docker DNS

Open your codespace on `shop-app` and log in to Docker Hub (`docker login -u <dockerhub-user>`). Nothing in this lab uses AWS.

## Step 1: A database with a named volume

A **named volume** is storage that Docker manages, outside every container. Create one, and start MySQL with its data folder inside the volume:

```bash
docker volume create shopdata
docker run -d --name db1 \
  -e MYSQL_ROOT_PASSWORD=lab-root \
  -e MYSQL_DATABASE=shop \
  -v shopdata:/var/lib/mysql \
  mysql:8.4
```

| Part | Meaning |
|---|---|
| `-e MYSQL_ROOT_PASSWORD=…` | the image reads its settings from the environment, like shop-app |
| `-e MYSQL_DATABASE=shop` | create an empty database called `shop` at the first start |
| `-v shopdata:/var/lib/mysql` | the volume `shopdata` appears inside the container at `/var/lib/mysql`, where MySQL keeps its files |

MySQL needs about 20 to 40 seconds the first time. Follow its log until you see `ready for connections` **on port 3306** (an earlier line says port 0: that is a temporary start), then press **Ctrl+C**:

```bash
docker logs -f db1
```

Create a table and one row:

```bash
docker exec -it db1 mysql -uroot -plab-root shop \
  -e "CREATE TABLE notes (id INT AUTO_INCREMENT PRIMARY KEY, text VARCHAR(100)); INSERT INTO notes (text) VALUES ('I survive');"
docker exec -it db1 mysql -uroot -plab-root shop -e "SELECT * FROM notes;"
```

(The warning about a password on the command line is fine in a lab.)

## Step 2: Delete the container, keep the data

```bash
docker rm -f db1
docker run -d --name db2 \
  -e MYSQL_ROOT_PASSWORD=lab-root \
  -v shopdata:/var/lib/mysql \
  mysql:8.4
```

Wait about 15 seconds (it starts faster now: the database already exists), then:

```bash
docker exec -it db2 mysql -uroot -plab-root shop -e "SELECT * FROM notes;"
```

Your row `I survive` is still there, in a new container. Compare with Lab 32, Step 6.

```bash
docker volume ls
docker volume inspect shopdata
```

`Mountpoint` shows where Docker keeps the files on the host.

**Question 93:** `db1` was deleted, but the row survived in `db2`. Where exactly was the row stored, and why did `rm -f` not delete it? What command **would** delete it?

## Step 3: A bind mount for live editing

A **bind mount** connects a folder **you** choose on the host to a folder in the container. Perfect while developing:

```bash
mkdir -p ~/site
echo '<h1>Edited on my disk</h1>' > ~/site/index.html
docker run -d --name site -p 8080:80 -v ~/site:/usr/share/nginx/html:ro nginx:1.27-alpine
curl localhost:8080
```

Now open `~/site/index.html` in the editor (`code ~/site/index.html`), change the heading, save, and run `curl localhost:8080` again (or refresh port 8080 in the browser). The change is live: no new image, no restart.

`:ro` means read-only for the container. Check it:

```bash
docker exec site sh -c 'echo hacked > /usr/share/nginx/html/index.html'
```

`Read-only file system`.

**Question 94:** what is the difference between the named volume in Step 1 and the bind mount in Step 3: who chooses where the files live, and when would you use each one?

## Step 4: Containers that find each other

Containers on Docker's **default** network cannot find each other by name. Try to reach `db2` by name from another container:

```bash
docker run --rm alpine:3.20 ping -c 2 db2
```

`ping: bad address 'db2'`. Now create your own network and connect `db2` to it:

```bash
docker network create shopnet
docker network connect shopnet db2
docker run --rm --network shopnet alpine:3.20 ping -c 2 db2
```

It answers: on a network **you** create, Docker runs a small DNS that turns container names into their addresses. A MySQL client in another container can now use the name `db2` as its server:

```bash
docker run --rm --network shopnet mysql:8.4 \
  mysql -h db2 -uroot -plab-root shop -e "SELECT * FROM notes;"
```

```bash
docker network inspect shopnet
```

The `Containers` section lists `db2` with its private IP address.

**Question 95:** why did the name `db2` work on `shopnet` but not on the default network? `db2` has no `-p`: can you reach port 3306 from the codespace or the internet? Which AWS idea from Session 8 does this remind you of?

## Step 5: Clean up

```bash
docker rm -f db2 site
docker network rm shopnet
docker volume rm shopdata
docker ps -a
docker volume ls
```

The last two commands show no containers and no `shopdata`. Keep the images (`mysql:8.4`, `nginx:1.27-alpine`): Lab 36 uses MySQL again.

## Common problems

| Message | What to do |
|---|---|
| `ERROR 2002 (HY000): Can't connect to local MySQL server through socket` | MySQL is still starting. Wait and follow `docker logs -f db1`. |
| `ERROR 1045 (28000): Access denied for user 'root'` | Wrong password, or the volume already held a database made with another password: the `-e` password is used only at the very first start. |
| `ERROR 1146: Table 'shop.notes' doesn't exist` in Step 2 | `db2` did not get `-v shopdata:/var/lib/mysql`. |
| `Error response from daemon: remove shopdata: volume is in use` | A container still uses it: remove the container first. |
| `docker: invalid reference format` | A line break after `\` must be the last character on the line: no space after it. |

## Done when

Your row survived a deleted container, you edited a page live through a bind mount, two containers found each other by name, everything is cleaned up, and you can answer Questions 93 to 95.

## Submit in Google Classroom

Your answers to Questions 93 to 95, and the output of `docker run --rm --network shopnet mysql:8.4 mysql -h db2 …` from Step 4.

---

Previous: [Homework 12](homework-12.md) · Next: [Lab 36](lab-36-compose.md) · [All labs](../README.md)
