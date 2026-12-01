import json
import logging
import os
import sys
import time

from flask import Flask, g, jsonify, render_template, request
from flask_sqlalchemy import SQLAlchemy
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from sqlalchemy import text

APP_VERSION = os.getenv("APP_VERSION", "dev")
APP_COLOR = os.getenv("APP_COLOR", "blue")


# ---------- logging (one json object per line so loki can parse it) ----------
class JsonFormatter(logging.Formatter):
    def format(self, record):
        data = {
            "time": self.formatTime(record, "%Y-%m-%dT%H:%M:%S"),
            "level": record.levelname,
            "msg": record.getMessage(),
            "version": APP_VERSION,
            "color": APP_COLOR,
        }
        if hasattr(record, "extra_data"):
            data.update(record.extra_data)
        return json.dumps(data)


log = logging.getLogger("bookshelf")
handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
log.addHandler(handler)
log.setLevel(os.getenv("LOG_LEVEL", "INFO"))


# ---------- metrics ----------
REQUESTS = Counter("http_requests_total", "Total HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency", ["path"])
BOOKS_ISSUED = Gauge("bookshelf_books_issued", "Books currently issued")

db = SQLAlchemy()


class Book(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    title = db.Column(db.String(200), nullable=False)
    author = db.Column(db.String(120), nullable=False)
    issued_to = db.Column(db.String(120), nullable=True)

    def to_dict(self):
        return {
            "id": self.id,
            "title": self.title,
            "author": self.author,
            "available": self.issued_to is None,
            "issued_to": self.issued_to,
        }


def load_seed_data(path):
    if not path or not os.path.exists(path):
        return
    if Book.query.count() > 0:
        return
    with open(path) as f:
        for item in json.load(f):
            db.session.add(Book(title=item["title"], author=item["author"]))
    db.session.commit()
    log.info("seed data loaded", extra={"extra_data": {"file": path}})


def init_db():
    seed = os.getenv("SEED_FILE", os.path.join(os.path.dirname(__file__), "data", "books.json"))
    if db.engine.dialect.name != "postgresql":
        db.create_all()
        load_seed_data(seed)
        return
    # blue and green pods start at the same time, so only one of them
    # should create the tables and load the seed data
    with db.engine.connect() as conn:
        conn.execute(text("SELECT pg_advisory_lock(4242)"))
        try:
            db.create_all()
            load_seed_data(seed)
        finally:
            conn.execute(text("SELECT pg_advisory_unlock(4242)"))


def create_app(db_url=None):
    app = Flask(__name__)
    app.config["SQLALCHEMY_DATABASE_URI"] = db_url or os.getenv("DATABASE_URL", "sqlite:///bookshelf.db")
    app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False
    # check the connection before using it, so pods recover after a db restart
    app.config["SQLALCHEMY_ENGINE_OPTIONS"] = {"pool_pre_ping": True}
    db.init_app(app)

    with app.app_context():
        init_db()

    @app.before_request
    def start_timer():
        g.start = time.time()

    @app.after_request
    def record(response):
        if request.path == "/metrics":
            return response
        took = time.time() - g.start
        path = request.url_rule.rule if request.url_rule else "unknown"
        REQUESTS.labels(request.method, path, response.status_code).inc()
        LATENCY.labels(path).observe(took)
        log.info("request", extra={"extra_data": {
            "method": request.method,
            "path": request.path,
            "status": response.status_code,
            "ms": round(took * 1000, 2),
        }})
        return response

    @app.route("/")
    def home():
        books = Book.query.order_by(Book.id).all()
        return render_template("index.html", books=books, version=APP_VERSION, color=APP_COLOR)

    @app.route("/health")
    def health():
        return jsonify(status="ok")

    @app.route("/ready")
    def ready():
        try:
            db.session.execute(text("SELECT 1"))
            return jsonify(status="ready")
        except Exception as e:
            db.session.rollback()
            log.error("database not reachable", extra={"extra_data": {"error": str(e)}})
            return jsonify(status="db error"), 503

    @app.route("/version")
    def version():
        return jsonify(version=APP_VERSION, color=APP_COLOR)

    @app.route("/metrics")
    def metrics():
        BOOKS_ISSUED.set(Book.query.filter(Book.issued_to.isnot(None)).count())
        return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}

    @app.route("/api/books", methods=["GET"])
    def list_books():
        books = Book.query.order_by(Book.id).all()
        return jsonify([b.to_dict() for b in books])

    @app.route("/api/books", methods=["POST"])
    def add_book():
        data = request.get_json(silent=True) or {}
        title = (data.get("title") or "").strip()
        author = (data.get("author") or "").strip()
        if not title or not author:
            return jsonify(error="title and author are required"), 400
        book = Book(title=title, author=author)
        db.session.add(book)
        db.session.commit()
        log.info("book added", extra={"extra_data": {"book_id": book.id}})
        return jsonify(book.to_dict()), 201

    @app.route("/api/books/<int:book_id>", methods=["GET"])
    def get_book(book_id):
        book = db.session.get(Book, book_id)
        if not book:
            return jsonify(error="book not found"), 404
        return jsonify(book.to_dict())

    @app.route("/api/books/<int:book_id>", methods=["DELETE"])
    def delete_book(book_id):
        book = db.session.get(Book, book_id)
        if not book:
            return jsonify(error="book not found"), 404
        db.session.delete(book)
        db.session.commit()
        return "", 204

    @app.route("/api/books/<int:book_id>/issue", methods=["POST"])
    def issue_book(book_id):
        book = db.session.get(Book, book_id)
        if not book:
            return jsonify(error="book not found"), 404
        student = ((request.get_json(silent=True) or {}).get("student") or "").strip()
        if not student:
            return jsonify(error="student name is required"), 400
        if book.issued_to:
            log.warning("book already issued", extra={"extra_data": {"book_id": book_id}})
            return jsonify(error="book is already issued"), 409
        book.issued_to = student
        db.session.commit()
        log.info("book issued", extra={"extra_data": {"book_id": book_id, "student": student}})
        return jsonify(book.to_dict())

    @app.route("/api/books/<int:book_id>/return", methods=["POST"])
    def return_book(book_id):
        book = db.session.get(Book, book_id)
        if not book:
            return jsonify(error="book not found"), 404
        if not book.issued_to:
            return jsonify(error="book was not issued"), 409
        book.issued_to = None
        db.session.commit()
        log.info("book returned", extra={"extra_data": {"book_id": book_id}})
        return jsonify(book.to_dict())

    @app.errorhandler(500)
    def server_error(e):
        log.error("internal error", extra={"extra_data": {"error": str(e)}})
        return jsonify(error="internal server error"), 500

    return app


app = create_app()

if __name__ == "__main__":
    # dev server only - in docker/k8s gunicorn is used
    app.run(host=os.getenv("HOST", "127.0.0.1"), port=int(os.getenv("PORT", "5000")))
