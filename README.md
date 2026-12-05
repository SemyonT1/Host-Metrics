# Host Metrics

Python-сервис, который определяет окружение запуска и публикует метрики Prometheus. Ansible разворачивает его на Rocky Linux двумя способами: как службу systemd или как контейнер Docker

## Структура проекта

```text
host-metrics/
├── .gitignore
├── README.md
├── app_deploy_playbook.yml
├── inventory.example.ini
└── roles/
    └── host_metrics/
        ├── files/
        │   ├── Dockerfile
        │   ├── app.py
        │   ├── host-metrics.service
        │   └── requirements.txt
        ├── handlers/
        │   └── main.yml
        └── tasks/
            ├── docker.yml
            ├── main.yml
            └── systemd.yml
```

## Требования

- ВМ с Rocky Linux 10, Python 3, SSH.
- Пользователь ВМ с правами `sudo`.
- Ansible на хосте с Linux или WSL.
- Для контейнеризации Docker Engine и Buildx на ВМ,
  а также коллекция `community.docker` на хосте.


## Настройка подключения

В каталоге репозитория скопировать шаблон inventory:

```bash
cp inventory.example.ini inventory.ini
```

Указать в `inventory.ini` IP своей ВМ и имя пользователя Linux.
В командах ниже заменить `~/.ssh/rocky_server` на путь к своему приватному
ключу. Соответствующий публичный ключ должен быть добавлен на ВМ.

```bash
ansible -i inventory.ini servers -m ansible.builtin.ping \
  --private-key ~/.ssh/rocky_server
```

Успешное подключение вернёт `"ping": "pong"`.

## Развёртывание через systemd

Выполнить на хосте из каталога репозитория:

```bash
ansible-playbook -i inventory.ini app_deploy_playbook.yml -K \
  --private-key ~/.ssh/rocky_server
```

Ansible копирует приложение в `/opt/host-metrics`, создаёт виртуальное
окружение Python, устанавливает зависимости и включает автозапуск службы.

На ВМ можно проверить состояние службы и ответ сервиса:

```bash
systemctl is-active host-metrics.service
systemctl is-enabled host-metrics.service
curl http://127.0.0.1:8080/
```

В VirtualBox ожидаемая метка окружения — `environment="vm"`.

## Развёртывание в Docker

Выполнить на управляющей машине:

```bash
ansible-galaxy collection install community.docker
ansible-playbook -i inventory.ini app_deploy_playbook.yml -K \
  --private-key ~/.ssh/rocky_server \
  -e host_metrics_mode=docker
```

Ansible копирует файлы сборки на ВМ, собирает образ и запускает контейнер.
Тег образа вычисляется из содержимого `Dockerfile`, `app.py` и
`requirements.txt`. При изменении этих файлов создаётся образ с новым тегом.

Контейнер слушает порт `8080`, который опубликован на `127.0.0.1:8081` ВМ.
Разные порты позволяют проверить оба режима одновременно.

```bash
curl http://127.0.0.1:8081/
```

Ожидаемая метка окружения — `environment="container"`.

Чтобы отдельно проверить сборку образа, после доставки файлов выполни на ВМ:

```bash
cd /opt/host-metrics-docker
sudo docker build -t host-metrics:manual .
```

## Метрики

| Метрика | Значение |
|---|---|
| `host_environment_info` | Тип окружения в метке `environment`: `vm`, `container` или `physical` |
| `process_resident_memory_bytes` | Физическая память процесса в байтах |
| `process_cpu_seconds_total` | Накопленное процессорное время в секундах |
| `host_metrics_uptime_seconds` | Сколько секунд работает сервис |
