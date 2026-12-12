# vault/bootstrap — инициализация и unseal Vault (план, этап 3)

Решение D2: Shamir 5/3; **unseal-ключи и root token хранятся вне кластера,
репозитория, отчёта и чатов**. Инициализацию и unseal выполняет владелец
стенда вручную (команды ниже — на узле с kubeconfig; в данном стенде —
k8s-cp-1: `ssh debian@192.168.102.10`, далее команды с `sudo KUBECONFIG=...`).

Предусловие: релиз `vault` установлен из закреплённого чарта
(`charts/vault-0.32.0.tgz` + `vault/helm/values-ha-raft.yaml`); поды
`0/1 Running` (sealed, `Initialized: false`) — ожидаемо.

## 1. Инициализация (только vault-0!)

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-0 -- vault operator init
```

Вывод: 5 unseal-ключей (Shamir, порог 3) и initial root token.
**Сохранить вне кластера и репозитория** (менеджер паролей / локальный файл
вне репо). Повторный `init` на инициализированном кластере вернёт ошибку —
это нормально.

## 2. Unseal vault-0 (трижды, вводя по одному ключу)

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-0 -- vault operator unseal
# повторить 2 раза; после 3-го ключа: Sealed: false
```

## 3. raft join для vault-1 и vault-2

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-1 -- vault operator raft join -address https://vault-0.vault-internal:8201
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-1 -- vault operator unseal   # ×3 ключа

sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-2 -- vault operator raft join -address https://vault-0.vault-internal:8201
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-2 -- vault operator unseal   # ×3 ключа
```

Примечание: адрес join — headless-сервис `vault-internal`
(`publishNotReadyAddresses: true`, DNS используется для join-операций, см.
комментарий в шаблоне чарта). Если join вернёт ошибку соединения/протокола —
повторить с портом `8200` (API). Ключи unseal — те же 5 ключей, что и на
vault-0 (кластер один).

## 4. Проверка (gate этапа 3)

```bash
# 3 peers, один leader:
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-0 -- vault operator raft list-peers
# Sealed: false на всех трёх:
for p in vault-0 vault-1 vault-2; do
  sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec $p -- vault status | grep -E 'Sealed|HA Mode'
done
```

## 5. Failover (план 3.4)

Удалить под-лидер (`kubectl -n vault delete pod vault-<leader>`), убедиться,
что лидер сменился (`raft list-peers`); после рестарта под **требует unseal**
(шаг 2) — зафиксировать в отчёте.

## Автоматизация (*, п.8)

В GitLab CI — только validate/deploy/verify; init/unseal вручную (ключи не
должны попадать в логи и артефакты CI).