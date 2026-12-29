FROM python:3.13.18-alpine3.24 AS builder
WORKDIR /build
COPY requirements.txt .
RUN python -m venv /venv && /venv/bin/pip install --no-cache-dir -r requirements.txt \
    && /venv/bin/pip uninstall -y pip

FROM python:3.13.18-alpine3.24
ARG APP_VERSION=0.1.0
ARG GIT_SHA=unknown
LABEL org.opencontainers.image.title="devops-task" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.revision="${GIT_SHA}"
# pip is not needed at runtime; removing it reduces scan findings.
RUN python -m pip uninstall -y pip && adduser -D -H -u 10001 appuser
ENV APP_VERSION="${APP_VERSION}" PORT=8080 PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
WORKDIR /srv
COPY --from=builder /venv /venv
COPY app ./app
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["/venv/bin/python", "-c", "import os,urllib.request;urllib.request.urlopen('http://127.0.0.1:'+os.environ['PORT']+'/health',timeout=2)"]
CMD ["/venv/bin/python", "-m", "app.main"]
