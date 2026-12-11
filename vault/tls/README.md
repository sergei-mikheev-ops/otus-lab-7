# vault/tls — TLS для Vault (план, этап 2; пункты 6 и 7)

Каркас будет заполнен на этапе 2:

- **п.6 (обяз.):** self-signed CA + сертификат Vault; Secret для Ingress
  (TLS-терминация Traefik) и Secret с сертификатом для listener'а Vault
  (mount в поды, `tls_disable = 0` в `server.ha.raft.config`).
  SAN: `*.vault-internal`, `vault-active.vault.svc.cluster.local`,
  `vault-0/1/2.vault-internal`, внешнее имя Vault, IP 192.168.102.20 (при
  необходимости).
- **п.7 (*):** то же через cert-manager: self-signed `Issuer` -> CA `Issuer`
  -> `Certificate`; Secret создаётся автоматически.

Генерация/хранение: приватные ключи и CA — вне репозитория (правило ДЗ-7:
секреты не вносятся); в репозиторий попадают только публичные части
(CSR/ манифесты, где ключи не Required) и команды.