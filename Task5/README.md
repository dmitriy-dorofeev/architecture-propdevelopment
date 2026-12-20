# Задание 5. Управление трафиком внутри Kubernetes

Политики находятся в [non-admin-api-allow.yaml](non-admin-api-allow.yaml). Все четыре сервиса разворачиваются в namespace `propdevelopment-netpol`.

## Модель доступа

| Источник | Разрешённое назначение | TCP-порт |
| --- | --- | --- |
| `front-end` | `back-end-api` | 80 |
| `back-end-api` | `front-end` | 80 |
| `admin-front-end` | `admin-back-end-api` | 80 |
| `admin-back-end-api` | `admin-front-end` | 80 |

Остальной входящий трафик к этим подам запрещён, включая обращения между обычной и административной парами и от подов без метки. Симметричные ingress-политики разрешают новые соединения в обе стороны внутри пары. Ответные пакеты уже установленного TCP-соединения не требуют отдельной egress-политики.

## Требование к CNI

NetworkPolicy должен поддерживать CNI. Для проверки в Minikube используется Calico:

```bash
minikube start --cni=calico
```

Если кластер уже запущен с CNI без поддержки NetworkPolicy, манифесты будут приняты Kubernetes, но фактической изоляции не будет.

## Развёртывание

```bash
# Создать namespace и применить четыре политики
kubectl apply -f non-admin-api-allow.yaml

# Развернуть четыре nginx-сервиса с метками ролей
kubectl run front-end-app \
  -n propdevelopment-netpol --image=nginx --labels=role=front-end --expose --port=80
kubectl run back-end-api-app \
  -n propdevelopment-netpol --image=nginx --labels=role=back-end-api --expose --port=80
kubectl run admin-front-end-app \
  -n propdevelopment-netpol --image=nginx --labels=role=admin-front-end --expose --port=80
kubectl run admin-back-end-api-app \
  -n propdevelopment-netpol --image=nginx --labels=role=admin-back-end-api --expose --port=80

kubectl wait -n propdevelopment-netpol --for=condition=Ready pods --all --timeout=120s
```

## Проверка

Каждая команда создаёт временный тестовый под. Успешный `wget` означает разрешённое соединение; таймаут и ненулевой код возврата — заблокированное.

```bash
# Разрешено: обычный UI → обычный API
kubectl run test-user-allow --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine --labels=role=front-end \
  -- wget -q -T 2 -O /dev/null http://back-end-api-app

# Разрешено: обычный API → обычный UI
kubectl run test-user-reverse --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine --labels=role=back-end-api \
  -- wget -q -T 2 -O /dev/null http://front-end-app

# Разрешено: административный UI → административный API
kubectl run test-admin-allow --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine --labels=role=admin-front-end \
  -- wget -q -T 2 -O /dev/null http://admin-back-end-api-app

# Запрещено: обычный UI → административный API
kubectl run test-cross-deny --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine --labels=role=front-end \
  -- wget -q -T 2 -O /dev/null http://admin-back-end-api-app

# Запрещено: административный UI → обычный API
kubectl run test-admin-cross-deny --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine --labels=role=admin-front-end \
  -- wget -q -T 2 -O /dev/null http://back-end-api-app

# Запрещено: посторонний под без роли → обычный API
kubectl run test-unlabelled-deny --rm -i --restart=Never \
  -n propdevelopment-netpol --image=alpine \
  -- wget -q -T 2 -O /dev/null http://back-end-api-app
```

| Проверка | Ожидаемый результат |
| --- | --- |
| `front-end` → `back-end-api-app` | Успех |
| `back-end-api` → `front-end-app` | Успех |
| `admin-front-end` → `admin-back-end-api-app` | Успех |
| `admin-back-end-api` → `admin-front-end-app` | Успех по симметричной политике |
| `front-end` → `admin-back-end-api-app` | Таймаут |
| `admin-front-end` → `back-end-api-app` | Таймаут |
| Под без `role` → `back-end-api-app` | Таймаут |

## Принцип работы

Политика с `podSelector` включает изоляцию входящего трафика для выбранных подов. В `ingress` остаётся только разрешённая роль источника и порт 80; остальные источники отклоняются CNI. Пустой `podSelector` в правиле источника не используется, поэтому доступ не открывается всем подам namespace.

## Фактическая проверка

Политики проверены на Minikube с Kubernetes v1.37.0 и Calico. Четыре разрешённых сценария завершились успешным HTTP-запросом. Четыре запрещённых сценария — обычный UI → административный API, административный UI → обычный API, обычный API → административный API и под без роли → обычный API — завершились таймаутом, как и требовалось.
