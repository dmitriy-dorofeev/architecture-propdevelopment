# Задание 4. Ролевая модель доступа к Kubernetes

## Области разграничения

| Namespace | Назначение |
| --- | --- |
| `sales` | Витрина, онлайн-сделка, онлайн-тур и сервисы объектов недвижимости |
| `tenant-services` | ЖКУ, CRM собственников и мобильный backend |
| `smart-home` | Новые сервисы интеграции «Умного дома» |
| `data-platform` | DWH, ingestion и аналитические рабочие нагрузки |

## Таблица ролей

| Роль | Права роли | Группы пользователей |
| --- | --- | --- |
| `cluster-admin` (встроенная ClusterRole) | Полное администрирование кластера, включая узлы, секреты и RBAC. Назначается только через ClusterRoleBinding | `platform-engineers` — небольшая группа DevOps/SRE, ответственная за платформу |
| `secret-reader` (ClusterRole) | Только `get`, `list`, `watch` для Secret во всех namespace; изменение запрещено | `security-auditors` — специалист ИБ для расследования и проверки защиты секретов |
| `cluster-reader` (ClusterRole) | Только чтение основных ресурсов кластера и рабочих нагрузок: Pod, Service, ConfigMap, Event, Namespace, Node, Deployment, StatefulSet, Ingress, NetworkPolicy и других. Secret не входит в правила | `security-auditors`, `bi-readers` — аудиторы и аналитики, которым нужна наблюдаемость без изменения кластера |
| `namespace-configurator` (ClusterRole, применяемая через RoleBinding) | Чтение, создание, изменение и удаление рабочих нагрузок, Service, ConfigMap, PVC, Ingress и NetworkPolicy только в namespace привязки. Нет доступа к Secret, RBAC, узлам и другим namespace | `sales-developers` — разработчики домена продаж; аналогичные группы других доменов могут получить отдельную RoleBinding |

`namespace-configurator` является ClusterRole только для повторного использования одинакового набора прав. ClusterRoleBinding для неё не создаётся: RoleBinding в `sales` ограничивает действие роли одним namespace.

## Пользователи и членство в группах

Kubernetes не хранит пользователя как объект API. В клиентском X.509-сертификате `CN` задаёт имя пользователя, а `O` — группу. Привязки выполняются к группам, поэтому новый сотрудник получает нужные полномочия через группу без изменения RBAC-манифестов.

| Пользователь (`CN`) | Группа (`O`) | Итоговый доступ |
| --- | --- | --- |
| `alex` | `platform-engineers` | Администратор кластера |
| `maria` | `security-auditors` | Чтение ресурсов и Secret без права изменения |
| `ivan` | `bi-readers` | Только чтение ресурсов, без Secret и изменений |
| `olga` | `sales-developers` | Настройка рабочих нагрузок только в `sales`, без Secret и RBAC |

## Файлы

| Файл | Назначение |
| --- | --- |
| `01-create-users.sh` | Генерирует закрытые ключи и CSR, получает подписанные Kubernetes клиентские сертификаты и создаёт контексты kubeconfig |
| `02-create-roles.sh` | Создаёт namespace и ClusterRole |
| `03-bind-roles.sh` | Создаёт ClusterRoleBinding и RoleBinding для групп |

Порядок запуска и проверочные команды приведены в [README.md](README.md).
