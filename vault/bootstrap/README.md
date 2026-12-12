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

## 3. raft join для vault-1 и vault-2 (после unseal vault-0!)

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-1 -- \
  vault operator raft join -leader-ca-cert=@/vault/userconfig/vault-ca/ca.crt \
  https://vault-0.vault-internal:8200
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-1 -- vault operator unseal   # ×3 ключа

sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-2 -- \
  vault operator raft join -leader-ca-cert=@/vault/userconfig/vault-ca/ca.crt \
  https://vault-0.vault-internal:8200
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl -n vault exec -it vault-2 -- vault operator unseal   # ×3 ключа
```

Пояснения (лекция 18 + справка CLI Vault 1.21.2 `vault operator raft join
--help`):
- Адрес join — **API-адрес лидера**: порт **8200** (основной listener), а не
  8201. 8201 — `cluster_address` (raft-репликация между уже присоединёнными
  пирами); hand-shake join идёт через API-listener.
- Имя `vault-0.vault-internal` — headless-сервис `vault-internal`
  (`publishNotReadyAddresses: true` — подтверждено в кластере; DNS
  используется для join-операций, см. комментарий в шаблоне чарта).
  SAN сертификата `*.vault-internal` покрывает это имя.
- `-leader-ca-cert` — CA-сертификат лидера для проверки TLS-цепочки при
  join (путь — из ConfigMap `vault-ca`; в демо лекции путь был
  `/vault/userconfig/tls/` — это путь чарта Yandex, у нас — `vault-ca`).
  В подах также задан `VAULT_CACERT` — явный флаг не вреден.
- Ключи unseal — те же 5 ключей, что и на vault-0 (кластер один).
- Если какая-либо команда вернёт `permission denied` — выполнить в этом
  поде `vault login` с initial root token из вывода init (ключи/токен —
  вне репозитория и логов).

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