# vault/bootstrap — инициализация и unseal Vault (план, этап 3)

Каркас будет заполнен на этапе 3. Порядок (решение D2 — Shamir 5/3, ключи
вне кластера и вне репозитория):

1. `helm upgrade --install vault charts/vault-0.32.0.tgz -n vault
   --create-namespace -f vault/helm/values-ha-raft.yaml` — поды `0/1 Running`
   (sealed) — ожидаемо.
2. `kubectl -n vault exec vault-0 -- vault operator init` — **выполняет
   владелец стенда** (unseal-ключи и root token не попадают в репозиторий,
   отчёт, чаты и логи CI; вывод инициализации — только в терминал владельца).
3. Unseal всех трёх подов ключами Shamir (по 3 ключа на под).
4. `vault operator raft join` для vault-1/vault-2 (с CA), `vault operator
   raft list-peers` — 3 peers, один leader.
5. Проверка failover: удалить leader-под, убедиться в смене лидера; после
   рестарта под требует unseal (процедура — в README репозитория).

Автоматизация (*, п.8): в GitLab CI — только `validate`/`deploy`/`verify`;
init/unseal — вручную (защита ключей; план, этап 7.1).