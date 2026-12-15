# lab_4 — infra-pipeline лабораторного стенда

Репозиторий infrastructure-pipeline курса OTUS «DevOps. Профессиональный уровень»:
создание виртуальной инфраструктуры (Proxmox) и Kubernetes-кластера, хранилище
Rook-Ceph, а с ДЗ-7 — **Vault в Kubernetes (HA) и Kubernetes Auth**.

## Состав репозитория

| Каталог/файл | Назначение | ДЗ |
|---|---|---|
| `terraform/` | ВМ Proxmox (PVE-кластер + k8s-ноды) через bpg/proxmox | ДЗ-4/5 |
| `ansible/` | playbooks подготовки узлов и проверки кластера | ДЗ-4/5 |
| `rook/` | values Rook-Ceph и ceph-csi-drivers, тестовые PVC/pod | ДЗ-5 |
| `charts/` | закреплённые helm-чарты (rook-ceph, rook-ceph-cluster, ceph-csi-drivers, **vault**) | ДЗ-5/7 |
| `tools/` | закреплённые бинарники (helm v3.22.2) — get.helm.sh из лаборатории недоступен | ДЗ-5 |
| `vault/helm/` | **values Vault HA (Raft)** — `values-ha-raft.yaml` | ДЗ-7 |
| `vault/tls/` | **TLS для Vault** (п.6/п.7 плана) — заполняется на этапе 2 | ДЗ-7 |
| `vault/bootstrap/` | **процедура init/unseal/raft join** — заполняется на этапе 3 | ДЗ-7 |
| `demo/` | **namespace `demo`**: SA, RBAC, ConfigMap со скриптом, Job (п.9 плана) | ДЗ-7 |
| `.gitlab-ci.yml` | pipeline: validate → plan → apply → deploy → verify → prepare → storage → verify-storage → **vault** | ДЗ-4/5/7 |

Pipeline запускается на push в `main`. `apply` — manual; цепочки deploy/storage
не запускаются без явного действия. Job `vault-lint` (stage `vault`) валидирует
чарт Vault и манифесты `demo/` офлайн (`helm lint` + `kubectl apply --dry-run=client`).

## ДЗ-7: Vault HA (Raft) + Kubernetes Auth

Цель: отказоустойчивый Vault (3 пода, Integrated Raft Storage) и доставка
секрета из Vault в pod'ы Kubernetes через Kubernetes Auth (роль, привязанная
к ServiceAccount namespace `demo`) и Job, кладущий секрет в k8s Secret.

### Ключевые решения (план `DZ7_requirements_and_plan_v1.0.md`)

- **D1** — бэкенд: Integrated Raft Storage (официально поддерживается);
  PostgreSQL (*) — этап 8.
- **D2** — unseal: Shamir 5/3; **unseal-ключи и root token хранятся вне
  кластера, репозитория, отчёта и чатов**; init/unseal выполняет владелец
  стенда вручную.
- **D3** — TLS: сначала self-signed Secret (п.6), затем cert-manager (*, п.7).
- **D4** — доставка секрета: скрипт в ConfigMap + Job (образ с curl/jq/kubectl).
- **D6** — автоматизация (*): GitLab CI (validate → deploy-vault → verify);
  init/unseal — только вручную.
- Чарт: `hashicorp/vault` **0.32.0** (образ Vault **1.21.2** — последняя
  1.x-линейка; 2.x лекциями не покрыт). Чарт закреплён в `charts/`
  (sha256 сверен с digest в индексе helm.releases.hashicorp.com).
- Ресурсы: 3 × (250m / 256Mi), PVC 2Gi `ceph-block`, podAntiAffinity по
  хостам (дефолт чарта); injector/csi/ui-Service отключены.

### Этап 0 (выполнено): ресурсы стенда

Диагностика и снижение requests Rook зафиксированы в `rook/rook-ceph-cluster-values.yaml`
(mon 500m/512Mi, osd 500m/2Gi + `osd_memory_target` 1.5Gi, mgr 250m/512Mi) —
workers были заняты на 97–98% по requests при фактическом потреблении < 10%
CPU. Подробности — в отчёте ДЗ-7 (этап 0).

### Установка Vault (этап 3)

```bash
# 1. Развёртывание (идемпотентно):
helm upgrade --install vault charts/vault-0.32.0.tgz \
  -n vault --create-namespace -f vault/helm/values-ha-raft.yaml

# 2. Поды в состоянии 0/1 Running (sealed) — ожидаемо.

# 3. Инициализация — ВЫПОЛНЯЕТ ВЛАДЕЛЕЦ СТЕНДА (ключи не логируются):
kubectl -n vault exec -it vault-0 -- vault operator init
#    -> сохранить unseal-ключи (5) и root token вне кластера/репозитория.

# 4. Unseal всех трёх подов (по 3 ключа):
kubectl -n vault exec -it vault-0 -- vault operator unseal
kubectl -n vault exec -it vault-1 -- vault operator unseal
kubectl -n vault exec -it vault-2 -- vault operator unseal

# 5. Проверка: 3 raft peers, один leader, Sealed=false на всех:
kubectl -n vault exec -it vault-0 -- vault operator raft list-peers
kubectl -n vault exec -it vault-0 -- vault status
```

Полная процедура (включая `raft join`, failover и unseal после рестарта пода)
— в `vault/bootstrap/README.md` и в README отчёта (этап 9).

### Этапы 4–7 (выполнено)

- **Этап 4 — Ingress (п.6):** `vault/ingress/ingressroute.yaml` (IngressRoute
  `scheme: https` + `serversTransport: vault-backend`) + `serverstransport.yaml`.
  В Traefik 3.8 у классического Ingress нет аннотации ServersTransport —
  использован IngressRoute (отклонение в отчёте). Проверка:
  `curl --cacert ca.crt https://vault.lab/v1/sys/health` → 200.
- **Этап 5 — Kubernetes Auth (п.9, часть 1):** auth-метод `kubernetes`,
  KV v2 на `secret/`, policy `demo-policy` (read только `secret/data/ipcalc`),
  роль `vault-demo` (SA `vault-demo`, ns `demo`, ttl 1h/max 4h). Тесты:
  позитивный логин — 200; чужой SA/namespace — 403; чужой путь — 403.
- **Этап 6 — Job в `demo` (п.9, часть 2):** `demo/*.yaml` (namespace, SA,
  RBAC, ConfigMap CA + скрипт, Job); образ `vault-demo:0.1.0` (alpine + curl +
  jq + kubectl, `services/vault-demo/Dockerfile`, сборка джобой
  `vault-demo-image`). Job Complete; k8s Secret `vault-ipcalc` создан;
  повторный запуск идемпотентен (`unchanged`).
- **Этап 7 (*) — автоматизация (п.8):** джобы `deploy-vault` (helm upgrade
  --install + проверка статуса) и `vault-demo-image` — success.
- **Пункт 7 (*) — cert-manager (п.7):** манифесты v1.21.3 закреплены в
  `cert-manager/manifests/` (helm-репозиторий недоступен — NXDOMAIN);
  `cert-manager/vault-cert.yaml` — Issuer/Certificate, все READY=True.

### Безопасность

- Секреты (unseal/recovery keys, root token, kubeconfig, токены, пароли БД)
  **не вносятся** в репозиторий, отчёт и чаты.
- В CI init/unseal не автоматизирован; ключи не попадают в логи и артефакты.
- Роль Vault для `demo` — least privilege (чтение только своего пути KV v2);
  RBAC Job'а — только Secret'ы в namespace `demo`.

## Отклонения от задания (Yandex Cloud → Proxmox)

Задание написано под Yandex Cloud; стенд — собственный Proxmox-кластер
(ДЗ-4/5). Отклонения зафиксированы в плане (`DZ7_requirements_and_plan_v1.0.md`,
раздел 2) и будут описаны в отчёте: Managed Kubernetes → собственный кластер;
KMS/auto-unseal → Shamir; routing table → MetalLB-пул + Ingress Traefik;
чарт `yandex-cloud/vault` → официальный `hashicorp/vault`.