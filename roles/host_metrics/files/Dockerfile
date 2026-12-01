FROM python:3.12-slim

WORKDIR /app

ENV METRICS_BIND_ADDRESS=0.0.0.0

COPY requirements.txt .
RUN python -m pip install --no-cache-dir -r requirements.txt

COPY app.py .

CMD ["python", "app.py"]
