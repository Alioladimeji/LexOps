# Container Review Skill

When invoked, perform a structured review of the LexiOps Dockerfile and container configuration.

## 1. Base image

- Is a `python:3.x-slim` image used (not full, not alpine)?
- Is the Python version pinned to a specific minor version (e.g., `3.12`), not `latest`?
- Is the base image reasonably recent and actively maintained?

## 2. Non-root execution

- Is a system group and user created before the application runs?
- Is `USER <non-root>` set before the `CMD`?
- Is the working directory owned by the non-root user?
- Does the container never run as `root` (UID 0)?

## 3. Layer efficiency

- Is `requirements.txt` copied and installed BEFORE application code?
  (Ensures pip install is cached and not re-run on every code change.)
- Is `--no-cache-dir` passed to `pip install`?
- Are there any unnecessary files copied (`.git`, `terraform/`, `tests/`, `.env`)?

## 4. Secret exposure

- Are there any `ENV` instructions setting tokens, passwords, or API keys?
- Are there any `ARG` instructions that could bake secrets into layers?
- Is `.dockerignore` present and does it exclude `.env` files?
- Are AWS credentials absent from the Dockerfile and requirements?

## 5. Dependency management

- Are dependencies installed from `requirements.txt` (not pip install <package> inline)?
- Are all packages in `requirements.txt` pinned to exact versions (`==x.y.z`)?
- Is `requirements-dev.txt` NOT copied into the production image?
- Are test dependencies absent from the production image?

## 6. Container health check

- Is a `HEALTHCHECK` or container-level health check configured?
- Does the health check target `/health`?
- Is the `startPeriod` long enough for the application to initialise?

## 7. Working directory and EXPOSE

- Is `WORKDIR` set to a non-root path (e.g., `/app`)?
- Is port 8000 `EXPOSE`d?

## 8. CMD / entrypoint

- Is Uvicorn started with `--host 0.0.0.0` (not `127.0.0.1`)?
- Is port 8000 specified in the CMD?
- Is `--proxy-headers` set so that the ALB's `X-Forwarded-*` headers are trusted?

## 9. ECS compatibility

- Does the Dockerfile use a port mapping consistent with the ECS task definition (8000)?
- Is the image buildable from the `application/` directory as context?
  ```
  docker build -t lexiops:test -f application/Dockerfile application/
  ```
- Does the application start successfully in a container with these environment variables?
  ```
  AWS_REGION=us-west-1
  DYNAMODB_TABLE=lexiops-operations-dev
  ```

## 10. Image size

- Run `docker images lexiops:test` and note the reported size.
- Is the image under 200 MB?
- Are there obvious size reduction opportunities (removing build tools, temporary files)?

## 11. Build test

Run the build and verify it completes without errors:
```bash
docker build -t lexiops-api:local -f application/Dockerfile application/
docker run --rm -p 8000:8000 \
  -e AWS_REGION=us-west-1 \
  -e DYNAMODB_TABLE=test-table \
  lexiops-api:local
```
Then probe the health endpoint:
```bash
curl -s http://localhost:8000/health
```
Expected: `{"status":"healthy","service":"lexiops-api"}`
