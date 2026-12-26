# Image for the Rail Turnaround Checker.
# Two stages: "builder" installs the dependencies, "runtime" is what we ship.
# Later: container health check.

# ---- Stage 1: builder ----
# Installs packages into a virtual environment. Nothing from this stage
# ends up in the final image except that finished folder.
FROM python:3.12-slim AS builder

WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Copy only the dependency list first so Docker can cache the install step.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt


# ---- Stage 2: runtime ----
FROM python:3.12-slim AS runtime

# No .pyc files written, and logs show up straight away in `docker logs`.
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH"

# A dedicated user with no password, no login shell and no home folder.
# Fixed ID so file permissions are predictable.
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

# Bring in the installed packages from the builder stage.
COPY --from=builder /opt/venv /opt/venv

WORKDIR /app
# Code is owned by root and only readable by the app user, so a hacked
# app cannot change its own code.
COPY . .

# Everything from here on, including the running app, is not root.
USER app

# Document the port (does not publish it by itself). Above 1024, so no root needed.
EXPOSE 8000

# 0.0.0.0 so the app is reachable from outside the container.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
