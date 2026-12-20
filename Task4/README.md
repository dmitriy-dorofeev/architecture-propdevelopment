# Задание 4. Защита доступа к кластеру Kubernetes

Ролевая модель приведена в [RBAC_roles_table.md](RBAC_roles_table.md).

## Предварительные требования

- `minikube`, `kubectl` и `openssl`;
- bash на Linux, macOS или WSL;
- текущий kubeconfig-контекст с правами администратора Minikube, включая одобрение CertificateSigningRequest.

## Запуск

```bash
minikube start

cd Task4
bash 01-create-users.sh
bash 02-create-roles.sh
bash 03-bind-roles.sh
```

Первый скрипт создаёт пользователей через Kubernetes CSR API: закрытый ключ CA Minikube не требуется и не копируется. Файлы ключей и сертификатов сохраняются в `Task4/certs/`; этот каталог исключён из Git.

Если используется отдельный профиль Minikube и имя кластера в kubeconfig отличается от текущего контекста, перед запуском задайте `CLUSTER_NAME`.

## Проверка через созданные контексты

```bash
# alex: полный административный доступ
kubectl --context=alex auth can-i '*' '*' --all-namespaces                 # yes

# maria: чтение Secret и ресурсов, но не изменение
kubectl --context=maria auth can-i get secrets --all-namespaces            # yes
kubectl --context=maria auth can-i list pods --all-namespaces              # yes
kubectl --context=maria auth can-i delete secrets --all-namespaces         # no

# ivan: чтение ресурсов без Secret и изменений
kubectl --context=ivan auth can-i list pods --all-namespaces               # yes
kubectl --context=ivan auth can-i get secrets --all-namespaces             # no
kubectl --context=ivan auth can-i create deployment -n sales               # no

# olga: настройка только namespace sales, без Secret
kubectl --context=olga auth can-i create deployment -n sales               # yes
kubectl --context=olga auth can-i create deployment -n tenant-services     # no
kubectl --context=olga auth can-i get secrets -n sales                     # no
kubectl --context=olga auth can-i create rolebinding -n sales              # no
```

## Проверка без переключения контекста

Те же правила можно проверить от администратора через impersonation:

```bash
kubectl auth can-i get secrets --all-namespaces \
  --as=maria --as-group=security-auditors                                # yes
kubectl auth can-i create deployment -n tenant-services \
  --as=olga --as-group=sales-developers                                  # no
```

Скрипты идемпотентны для namespace, ролей и привязок. При повторном запуске создания пользователей формируются новые CSR с уникальным именем, а локальные ключи перезаписываются; прежние пользовательские ключи следует сохранить отдельно, если они ещё используются.

## Фактическая проверка

Решение проверено на Minikube с Kubernetes v1.37.0. Все четыре пользователя успешно получили сертификаты через CSR API. Все девять приведённых выше RBAC-проверок завершились с ожидаемым ответом `yes` или `no`.
