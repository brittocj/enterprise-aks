FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt \
    && useradd --create-home --uid 10001 appuser

COPY . .

RUN chown -R appuser:appuser /app

USER 10001

EXPOSE 5000

CMD ["python", "app.py"]
