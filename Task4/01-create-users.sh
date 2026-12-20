#!/usr/bin/env bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${CERTS_DIR:-${SCRIPT_DIR}/certs}"
CLUSTER_NAME="${CLUSTER_NAME:-$(kubectl config current-context)}"
EXPIRATION_SECONDS="${EXPIRATION_SECONDS:-31536000}"

USERS=(
  "alex:platform-engineers"
  "maria:security-auditors"
  "ivan:bi-readers"
  "olga:sales-developers"
)

for command_name in kubectl openssl; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "Не найдена команда: ${command_name}" >&2
    exit 1
  }
done

kubectl cluster-info >/dev/null

mkdir -p "${OUT_DIR}"
chmod 700 "${OUT_DIR}"

for pair in "${USERS[@]}"; do
  user="${pair%%:*}"
  group="${pair##*:}"
  csr_name="propdevelopment-${user}-$(date +%s)"

  echo "== Создание пользователя ${user}, группа ${group} =="

  openssl genrsa -out "${OUT_DIR}/${user}.key" 2048
  openssl req -new \
    -key "${OUT_DIR}/${user}.key" \
    -out "${OUT_DIR}/${user}.csr" \
    -subj "/CN=${user}/O=${group}"

  csr_base64="$(base64 < "${OUT_DIR}/${user}.csr" | tr -d '\n')"

  kubectl apply -f - <<EOF
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: ${csr_name}
spec:
  request: ${csr_base64}
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: ${EXPIRATION_SECONDS}
  usages:
    - client auth
EOF

  kubectl certificate approve "${csr_name}"

  certificate_base64=""
  for _ in $(seq 1 30); do
    certificate_base64="$(kubectl get csr "${csr_name}" -o jsonpath='{.status.certificate}')"
    if [[ -n "${certificate_base64}" ]]; then
      break
    fi
    sleep 1
  done

  if [[ -z "${certificate_base64}" ]]; then
    echo "Сертификат для ${user} не выдан за 30 секунд. Проверьте CSR ${csr_name}." >&2
    exit 1
  fi

  printf '%s' "${certificate_base64}" | openssl base64 -d -A -out "${OUT_DIR}/${user}.crt"

  kubectl config set-credentials "${user}" \
    --client-certificate="${OUT_DIR}/${user}.crt" \
    --client-key="${OUT_DIR}/${user}.key" \
    --embed-certs=true
  kubectl config set-context "${user}" \
    --cluster="${CLUSTER_NAME}" \
    --user="${user}"

  echo "Готов контекст ${user}; CSR: ${csr_name}"
done

echo
echo "Сертификаты находятся в ${OUT_DIR}. Каталог добавлен в .gitignore."
echo "Следующие шаги: bash 02-create-roles.sh && bash 03-bind-roles.sh"
