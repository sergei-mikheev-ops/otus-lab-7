# vault/tls — TLS для Vault (план, этап 2; пункты 6 и 7)

## п.6 (обяз.): self-signed сертификат — выполнено (этап 2)

Генерация — **вне репозитория** (приватные ключи CA и серверный ключ в
репозиторий/отчёт/чаты не вносятся; рабочие файлы — временные, на рабочей
станции/узле управления).

- **CA**: `CN=Vault Lab CA`, RSA 4096, срок 10 лет.
- **Сертификат сервера**: `CN=vault.lab`, RSA 2048, срок 825 дней, подпись CA.
- **SAN** (по лекции 18 + план 2.1):
  - `vault.lab` — внешнее имя (доступ с рабочей станции через `/etc/hosts`:
    `192.168.102.20 vault.lab`);
  - `vault-active.vault.svc.cluster.local`, `vault.vault.svc.cluster.local`;
  - `*.vault-internal`, `vault-0/1/2.vault-internal` (raft join / cluster_address);
  - `vault-0/1/2.vault-internal.vault.svc.cluster.local` (полные формы);
  - IP `192.168.102.20` (MetalLB-пул, Traefik).
- **Secret в кластере**: `vault/vault-tls` (tls-секрет: `tls.crt` + `tls.key`),
  используется и listener'ом Vault (mount `/vault/userconfig/vault-tls`),
  и Ingress'ом (этап 4).
- **Проверка** (gate этапа 2): `openssl s_client -connect vault.lab:443 -CAfile
  ca.crt` / `curl --cacert ca.crt https://vault.lab/...` — валидная цепочка.

## п.7 (*): cert-manager — будет сделано после обязательных пунктов

Схема: self-signed `Issuer` (vault-ca-selfsign) -> CA `Issuer` (vault-ca)
-> `Certificate` (vault-cert, те же SAN) -> Secret пересоздаётся cert-manager'ом;
проверить автоматическое обновление при смене SAN. Чарт jetstack/cert-manager
закрепляется в `charts/` (внешние helm-репозитории из лаборатории недоступны).

## Команды генерации (справочно; ключи не фиксировать в репозитории)

```bash
# CA
openssl req -x509 -newkey rsa:4096 -keyout ca.key -out ca.crt -days 3650 -nodes \
  -subj "/CN=Vault Lab CA/O=OTUS Lab" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
# серверный сертификат (CSR с SAN — файл san.cnf, список SAN выше)
openssl req -newkey rsa:2048 -keyout tls.key -out tls.csr -nodes -config san.cnf
openssl x509 -req -in tls.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out tls.crt -days 825 -sha256 -extfile san.cnf -extensions v3_req
# Secret в кластере (выполнять на узле с kubeconfig)
kubectl -n vault create secret tls vault-tls --cert=tls.crt --key=tls.key \
  --dry-run=client -o yaml | kubectl apply -f -
```