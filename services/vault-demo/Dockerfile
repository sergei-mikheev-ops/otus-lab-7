# ДЗ-7, п.9: образ для Job'а доставки секрета из Vault в k8s Secret.
# Состав: alpine + curl + jq + kubectl (решение D4 плана).
# kubectl закреплён в tools/ репозитория (dl.k8s.io из лаборатории может быть
# недоступен — как get.helm.sh / charts.cert-manager.io; паттерн ДЗ-5).
# Сборка — GitLab CI (джоба vault-demo-image, dind с --insecure-registry).
FROM alpine:3.22

RUN apk add --no-cache curl jq ca-certificates

COPY tools/kubectl-v1.36.4-linux-amd64.tar.gz /tmp/kubectl.tar.gz
RUN tar -xzf /tmp/kubectl.tar.gz -C /usr/local/bin kubectl \
    && chmod 0755 /usr/local/bin/kubectl \
    && rm /tmp/kubectl.tar.gz \
    && kubectl version --client=true
