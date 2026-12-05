# Host Metrics

Python-сервис, который определяет окружение запуска и публикует метрики Prometheus. Ansible разворачивает его на Rocky Linux двумя способами: как службу systemd или как контейнер Docker

## Структура проекта

```text
host-metrics/
├── .gitignore
├── README.md
├── app_deploy_playbook.yml
├── docker_install_playbook.yml
├── inventory.example.ini
├── infra/
│   ├── main.tf
│   └── install-rocky.sh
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
- Для создания ВМ с нуля: Terraform в WSL, VirtualBox на Windows и сборка образа ISO с Kickstart.
- Для контейнерного режима: коллекция `community.docker` в WSL. Docker Engine
  и Buildx на ВМ устанавливает отдельный плейбук.


## Создание ВМ через Terraform

Этот шаг нужен для развёртывания с нуля. Если Rocky Linux уже установлена, надо перейти к настройке подключения. Команды Terraform запускаются в WSL.
VirtualBox работает на Windows, а Terraform вызывает его через `VBoxManage.exe`.

### Подготовка установочного ISO

Для автоматической установки нужен ISO Rocky Linux 10 x86_64 со встроенным
Kickstart. Локальный файл `infra/ks.cfg` задаёт установку на тестовый VDI,
пакеты `openssh-server`, `python3` и `sudo`, пользователя `ansible` из
группы `wheel`, его публичный SSH-ключ и включение `sshd`.

В проверенном варианте Kickstart получает пакеты по сети через
`url --url=https://download.rockylinux.org/pub/rocky/10/BaseOS/x86_64/os/`.
Указание `poweroff` выключает ВМ после установки. Скрипт Terraform ждёт
этого выключения, чтобы переключить загрузку на диск.

На Linux с установленным `lorax` выполнить из каталога с ISO и
`ks.cfg`, подставив фактическое имя исходного образа:

```bash
sudo mkksiso --ks ks.cfg Rocky-10-x86_64-minimal.iso rocky-kickstart.iso
```

Сохранить готовый ISO в каталоге Windows, доступном из WSL. Образ использовать только
для новой тестовой ВМ с пустым диском.

### Создание ВМ и установка Rocky Linux

Проверить в `infra/main.tf` имя ВМ, путь к VDI и имя существующего адаптера
Host-only. Конфигурация использует имя `Rocky_Terraform_final` и VDI
`C:/Users/sam/Rocky_Terraform_final.vdi`. При запуске на другом компьютере
нужно свой путь к VDI. В сети Host-only включить DHCP.

Далее выполнить из корня репозитория в WSL. Путь к ISO указан для примера:

```bash
cd infra
terraform init
terraform workspace new rocky-final
terraform plan -var='rocky_iso_path=/mnt/c/Users/sam/Downloads/rocky-kickstart.iso'
terraform apply -var='rocky_iso_path=/mnt/c/Users/sam/Downloads/rocky-kickstart.iso'
```

Для каждого нового прогона нужно создавать отдельный workspace и использовать новое имя
ВМ и путь к VDI. Перед `apply` проверить, что план включает создание ВМ,
настройку ресурсов, подключение VDI и ISO, настройку сети и запуск
установки. Ресурс `terraform_data` отслеживает выполнение команд,
поэтому удаление ВМ вручную в VirtualBox само по себе не приводит к
её повторному созданию.

Terraform настраивает NAT для доступа к репозиториям и Host-only для SSH.
Скрипт `install-rocky.sh` запускает установку в фоновом режиме, ждёт
выключения ВМ, отсоединяет ISO и загружает Rocky Linux с VDI.

После загрузки в консоли ВМ выполнить `ip -br -4 addr`. Для подключения
использовать адрес интерфейса Host-only и пользователя из Kickstart
(`ansible` в примере). Далее вернуться в корень репозитория и проверить подключение
через Ansible по инструкции ниже.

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
  --private-key ~/.ssh/YOUR_PRIVATE_KEY
```

Успешное подключение вернёт `"ping": "pong"`.

## Развёртывание через systemd

Выполнить на хосте из каталога репозитория:

```bash
ansible-playbook -i inventory.ini app_deploy_playbook.yml -K \
  --private-key ~/.ssh/YOUR_PRIVATE_KEY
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

Сначала подготовить ВМ отдельным плейбуком. Он устанавливает Docker Engine
и Buildx и включает автозапуск Docker. Выполнить из корня репозитория в WSL:

```bash
ansible-playbook -i inventory.ini docker_install_playbook.yml -K \
  --private-key ~/.ssh/YOUR_PRIVATE_KEY
```

Затем запустить развёртывание микросервиса в Docker:

```bash
ansible-galaxy collection install community.docker
ansible-playbook -i inventory.ini app_deploy_playbook.yml -K \
  --private-key ~/.ssh/YOUR_PRIVATE_KEY \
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

Чтобы отдельно проверить сборку образа, после доставки файлов выполнить на ВМ:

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
