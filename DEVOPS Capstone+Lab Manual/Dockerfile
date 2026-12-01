# stage 1 - install python packages
FROM python:3.12-slim AS builder
WORKDIR /build
COPY app/requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# stage 2 - small runtime image
FROM python:3.12-slim
LABEL maintainer="Saksham Kumar" project="bookshelf"

RUN useradd --uid 1001 --create-home appuser
WORKDIR /app

COPY --from=builder /install /usr/local
COPY app/app.py .
COPY app/templates ./templates
COPY app/data ./data

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} \
    PYTHONUNBUFFERED=1

USER 1001
EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health')" || exit 1

# one worker with threads so the prometheus counters stay in one process.
# kubernetes adds more pods when more capacity is needed.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "app:app"]
