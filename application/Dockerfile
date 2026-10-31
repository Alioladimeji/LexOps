# LexiOps API container image
# Build context: the application/ directory (see CI and deploy workflows).

FROM python:3.12-slim

# Working directory inside the container
WORKDIR /app

# Install pinned application dependencies first to leverage layer caching.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Create a dedicated non-root user to run the application.
RUN addgroup --system appgroup && adduser --system --ingroup appgroup appuser

# Copy application code.
COPY main.py .

# Ensure the non-root user owns the application files.
RUN chown -R appuser:appgroup /app

# Drop privileges.
USER appuser

# Expose the FastAPI/Uvicorn port.
EXPOSE 8000

# Start the application with Uvicorn.
# --proxy-headers trusts the ALB's X-Forwarded-* headers.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]
