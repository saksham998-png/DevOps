def add(client, title="Clean Code", author="Robert C. Martin"):
    return client.post("/api/books", json={"title": title, "author": author})


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json["status"] == "ok"


def test_ready(client):
    r = client.get("/ready")
    assert r.status_code == 200


def test_version(client):
    r = client.get("/version")
    assert "version" in r.json
    assert "color" in r.json


def test_add_and_list_books(client):
    r = add(client)
    assert r.status_code == 201
    assert r.json["available"] is True

    r = client.get("/api/books")
    assert len(r.json) == 1
    assert r.json[0]["title"] == "Clean Code"


def test_add_book_missing_fields(client):
    r = client.post("/api/books", json={"title": ""})
    assert r.status_code == 400


def test_get_missing_book(client):
    r = client.get("/api/books/99")
    assert r.status_code == 404


def test_issue_and_return(client):
    book_id = add(client).json["id"]

    r = client.post(f"/api/books/{book_id}/issue", json={"student": "Rahul"})
    assert r.status_code == 200
    assert r.json["issued_to"] == "Rahul"

    # same book cannot be issued twice
    r = client.post(f"/api/books/{book_id}/issue", json={"student": "Priya"})
    assert r.status_code == 409

    r = client.post(f"/api/books/{book_id}/return")
    assert r.status_code == 200
    assert r.json["available"] is True


def test_issue_needs_student(client):
    book_id = add(client).json["id"]
    r = client.post(f"/api/books/{book_id}/issue", json={})
    assert r.status_code == 400


def test_return_not_issued(client):
    book_id = add(client).json["id"]
    r = client.post(f"/api/books/{book_id}/return")
    assert r.status_code == 409


def test_delete_book(client):
    book_id = add(client).json["id"]
    assert client.delete(f"/api/books/{book_id}").status_code == 204
    assert client.get(f"/api/books/{book_id}").status_code == 404


def test_home_page(client):
    add(client, "Let Us C", "Kanetkar")
    r = client.get("/")
    assert r.status_code == 200
    assert b"Let Us C" in r.data


def test_metrics(client):
    client.get("/health")
    r = client.get("/metrics")
    assert r.status_code == 200
    assert b"http_requests_total" in r.data
