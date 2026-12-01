import logging
import time
from pathlib import Path
import signal
import subprocess
import threading
import os
from prometheus_client import CollectorRegistry, ProcessCollector, Gauge, start_http_server

STARTED_AT = time.monotonic()

def probe_virtualization(option):
    result = subprocess.run(
        ["systemd-detect-virt", option],
        capture_output=True,
        text=True,
        timeout=5,
        check=False,
    )

    if result.returncode == 0:
        return True

    if result.returncode == 1 and result.stdout.strip() == "none":
        return False

    raise RuntimeError(
        f"Ошибка systemd-detect-virt {option}: "
        f"код={result.returncode}, stderr={result.stderr.strip()!r}"
    )


def detect_environment():
    # Контейнер проверяем первым, он может работать внутри ВМ.
    if Path("/.dockerenv").exists() or Path("/run/.containerenv").exists():
        return "container"

    if probe_virtualization("--container"):
        return "container"

    if probe_virtualization("--vm"):
        return "vm"

    return "physical"


def start_metrics_server(environment):
    """Создаёт метрику и запускает HTTP-сервер."""
    registry = CollectorRegistry()

    ProcessCollector(registry=registry)
    uptime = Gauge(
        "host_metrics_uptime_seconds",
        "Seconds since the host metrics service started",
        registry=registry,
    )
    uptime.set_function(lambda: time.monotonic() - STARTED_AT)
    
    environment_metric = Gauge(
        "host_environment_info",
        "Execution environment of the service (vm, container, physical).",
        ["environment"],
        registry=registry,
    )
    environment_metric.labels(environment=environment).set(1)

    return start_http_server(
        port=8080,
        addr=os.getenv("METRICS_BIND_ADDRESS", "127.0.0.1"),
        registry=registry,
    )


def main():
    logging.basicConfig(
        level=logging.INFO,
        format="%(levelname)s: %(message)s",
    )

    stopped = threading.Event()

    def handle_stop(signum, frame):
        stopped.set()

    signal.signal(signal.SIGINT, handle_stop)
    signal.signal(signal.SIGTERM, handle_stop)

    environment = detect_environment()
    server, thread = start_metrics_server(environment)

    logging.info(
        "Environment: %s; metrics: http://127.0.0.1:8080/",
        environment,
    )

    try:
        stopped.wait()
    finally:
        server.shutdown()
        server.server_close()
        thread.join()


if __name__ == "__main__":
    main()
