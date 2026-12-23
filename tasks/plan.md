# BOSS — план нового проекта

Дата: 2026-10-25. Основа: [BOSS_PLAN.md](../BOSS_PLAN.md).
Статус: Phoenix/SQLite, native folder selection, immutable source revisions,
автоматический Sync specs, task board/drawer, CLI detection и ручные Codex runs,
checks/review. Managed macOS workflow включает plan, checks, bounded fixes,
review, explicit integration и Done. При изменившемся target новый merge candidate
проходит сохранённые checks и свежий review до публикации. Pinned dependencies блокируют
новый Start до завершения prerequisite. Явная очередь сохраняет параметры и допускает
1–3 managed worker (default2); после restart ожидающие заявки требуют Resume. Manual runs и
интеграция остаются эксклюзивными. После Start Autopilot может выполнять независимые
задачи параллельно и интегрирует результаты по одному. Для проекта с документацией
он создаёт задачи из зафиксированных в Git требований и отдельно проверяет весь
проект. [Руководство по запуску](../docs/README.md) описывает роли, проверки и
повторную доработку. Открытые проверки платформ и поставки перечислены ниже.
Задачи: [todo.md](todo.md). Источники: [RESEARCH.md](../docs/RESEARCH.md).

Приоритет владельца от 2026-11-02: максимум автономной доставки, скорости и
минимум вопросов. Вопрос планировщика и исправимая ошибка сначала проходят
разбор другой моделью и новую реализацию. Sol выполняет основную работу, Luna —
небольшие изменения, Astra xhigh — сложные разборы и эскалацию. Первый проход
доказал эту цепочку до Done без промежуточного решения владельца на finite CLI
fixtures; общий regression: 660 passed, 1 Linux-only skipped (seed 1208).
Новый intake сохраняет до трёх попыток планирования, передаёт отказ другой модели
и привязывает принятый план к исходному commit. Проверка этого прохода записывается
в worklog за 2026-11-04. Текущий проход доводит реальную задачу47 до Done после таймаута: сохраняет
частичный код как непроверенный снимок, выполняет checks и передаёт его другой
модели для исправления. Конфликт merge-tree на автономии 1 чинится новым candidate от текущего target;
измерение реальных запусков остаётся следующим приоритетом.
контракт и границы — [AUTONOMY.md](../docs/AUTONOMY.md).

## Вывод

План задаёт правильную основу: локальный детерминированный координатор,
существующие CLI, Git worktrees, независимое review и проверяемый результат.
Elixir/OTP + Phoenix LiveView + SQLite соответствует этой задаче. Перенос старой
архитектуры Cuckoding не нужен: BOSS строится отдельными проверяемыми проходами.

Полный v0.1 — уже значительный продукт. Самый рискованный участок — управление
процессами и переходами между БД, Git и агентом. Его надо доказать до расширения UI.
Список модулей и таблиц в исходном плане — ориентир, а не список заготовок,
которые нужно создать сразу. Создаём контекст при появлении первого потребителя.

## Что уточнить в реализации

| Пробел исходного плана | Рабочее решение / проверка |
|---|---|
| Security и recovery стоят в Phase 5 | Loopback, сессия, CSRF, WebSocket origin — с BOSS-001; reconciliation и отмена — с первым runner. В Phase 5 остаётся расширенная проверка и упаковка. |
| Review может устареть после изменения кода | Checks и review фиксируют spec revision, base SHA, candidate SHA и конфигурацию проверок. Изменение любого из них инвалидирует относящееся к нему одобрение. |
| SQLite-транзакция не охватывает запуск процесса или Git | Сначала сохранить намерение и attempt ID, затем выполнить эффект, затем записать результат. После сбоя сверить эффект; не запускать повторно по одному статусу `running`. |
| PID не является устойчивой идентичностью процесса | Хранить attempt ID, PID, время старта и подтверждённую принадлежность. Не посылать сигнал произвольному PID после рестарта. Неизвестный исход → attention, не success. |
| Процесс завершился, но последнее событие ещё не прочитано | Завершать run после EOF обоих потоков и exit status; отдельно валидировать терминальный протокол адаптера. Ограничить размер строки/буфера и поток событий. |
| В модели нет постоянной истории переходов и результатов checks | Добавлять task events и check results вместе с первым workflow. State + transition event — одна транзакция. JSONL — экспорт/диагностика, БД — источник истины. Полное event sourcing не требуется. |
| «Ready to Merge» неоднозначен | По умолчанию manual integration: `ready_to_merge` ждёт действия, не считается Done и не разблокирует зависимые задачи. Done — только после интеграции и проверок результата. |
| Постинтеграционный тест падает уже после изменения target | Сначала собрать merge candidate в отдельном integration worktree и проверить. Публиковать только при совпадении ожидаемого target; сохранять before/after SHA. Если проверка после публикации упала — blocked, без автоматического reset пользовательской ветки. |
| Два экземпляра Boss / два Project указывают на один репозиторий | Первый MVP допускает одного владельца data directory. Идентичность репозитория определяется canonical Git common directory; очередь интеграции общая для его worktrees. Второй владелец получает явную ошибку. |
| Предсказанные file scopes не гарантируют безопасность | Default2, configurable1–3. DAG + эксклюзивная интеграция обязательны. Известные пересечения ожидают до implementation; неизвестные scopes показывают риск, merge checks обязательны. |
| Importer не определяет rename/delete/дубликаты ID | Explicit ID уникален внутри проекта; без ID ключ — относительный путь. Rename без ID — новая identity. Delete помечает missing, сохраняет историю; активный snapshot неизменяем. Ошибка одного файла не стирает предыдущий импорт. |
| Повтор A → B → A нельзя потерять из-за уникальности hash | Новая ревизия создаётся при изменении текущего содержимого. Hash обнаруживает no-op, но не заменяет последовательность revisions и stable spec identity. |
| Pause/Resume обещают больше возможностей, чем есть у CLI | Pause останавливает выдачу новых runs; текущий заканчивает шаг. Stop отменяет process group и сохраняет worktree. Resume продолжает разрешённый persisted шаг; session resume доступен только при capability адаптера. |
| Новый проект и существующий Git | **New project** создаёт репозиторий в пустой папке и сохраняет ТЗ в первом коммите как `docs/product.md`. **Connect repository** требует существующий репозиторий с коммитом. Запуск агентов остаётся отдельным действием. |

Это правила реализации; проверенные части отмечаются в `todo.md` и `.worklog/`.
Исходный BOSS_PLAN.md сохранён без изменений.

## Минимальная архитектура

- Один Phoenix/OTP application, один Ecto Repo на SQLite, один владелец БД.
- `Boss.Projects`: проверенный путь Git, spec identity, revisions, импорт.
- `Boss.Tasks`: task state, разрешённые переходы и сохранённые причины.
- `Boss.Agents`: два явных адаптера, детектор и runner. Общий интерфейс только
  по реально используемым операциям; никаких подключаемых plugin registries.
- Coordinator появляется вместе с первым run; DynamicSupervisor управляет
  жизненным циклом. Durable решение хранится в БД, PubSub обновляет интерфейс.
- Git и review выделяются при реализации соответствующего рабочего прохода.
- UI сначала: выбор папки проекта, board, детали task и понятные ошибки.
  По уточнению пользователя пути выбираются системным диалогом на машине BOSS;
  browser показывает их read-only. Локальный supervised helper вызывает macOS
  chooser или Linux Zenity, без desktop wrapper. Выбор хранится на сервере,
  регистрация повторно проверяет Git и границу specs внутри проекта.

Не создавать сразу все 11 таблиц из исходного плана. В первой цепочке нужны
projects, stable spec identity, revisions, tasks и task events; runs/checks/reviews
добавляются по мере реализации gates. Agent capabilities можно сначала хранить
как результат probe и snapshot в run, без отдельного справочника агентов.

## Решения о зависимостях

- `ecto_sqlite3` — Ecto adapter; `Exqlite` — нижележащий driver. Указать оба уровня
  правильно; не писать собственный SQLite adapter. Короткие транзакции,
  ограниченная конкуренция записи, тесты busy/rollback.
- Обычный Markdown хранится как текст. Markdown parser нужен при рендеринге,
  frontmatter parser — при включении optional metadata; не писать YAML regex-парсер.
- Ручной Sync реализован с yaml_elixir 2.12.2/yamerl 0.10.0. Полный bounded scan
  и запись выполняются в одной immediate-транзакции; explicit ID сохраняет identity
  при move, missing не стирает history, task остаётся pinned. Polling с debounce
  использует один owned sweep: повтор через 2 секунды после завершения, changed
  source проверяется повторным полным scan через 300 ms. No-op не пишет в БД.
  `FileSystem` добавлять,
  только если polling не удовлетворяет проверяемому требованию.
- Прямой supervised process — первый кандидат. `ex_cmd` проверяется spike:
  backpressure полезен, но его public stream options не доказывают независимый
  захват stderr и убийство всего дерева. Выбор Port/ex_cmd — после теста, не сейчас.
- tmux, ACP, desktop shell, workflow canvas, remote workers и plugin marketplace
  не нужны для первого полного прохода. Без tmux не обещать автоматическое
  переподключение к stdout процесса после аварии backend.

Официальные источники: [SQLite adapter](https://hexdocs.pm/ecto_sqlite3/Ecto.Adapters.SQLite3.html),
[ExCmd stream](https://hexdocs.pm/ex_cmd/ExCmd.html).

## Порядок реализации

1. **Phase 0:** source research + runner/worktree spike. Реальный harmless run,
   split JSONL, stderr, exit, timeout, descendant cancellation и авария backend.
2. **BOSS-001 → 004:** минимальный Phoenix/SQLite; проект, revisions и task;
   идемпотентный импорт; persisted transitions. Защита loopback включена сразу.
3. **BOSS-005 → 010:** пользователь импортирует 3 specs, видит board; один Codex
   run в отдельном worktree; logs, Stop/Retry и честный interrupted после сбоя.
4. **BOSS-011 → 014:** architect → developer → checks → independent reviewer;
   отдельно обработать invalid verdict, changes requested, spec revision и лимит 3.
5. **BOSS-015 → 016:** DAG, максимум 2 workers и сериализованная интеграция.
6. **BOSS-017 → 018:** расширенная матрица восстановления, UX и macOS/Linux release.
   Базовые recovery/security к этому моменту уже существуют.

Критерий первого полезного результата: три spec создают ровно три устойчивые
карточки, одна задача проходит отдельный worktree и проверки, ошибка не маскируется
как Done. Полный MVP дополнительно требует независимого review и интеграции.

## Доказательства и открытые проверки

Первый проход закрепил Elixir 1.20.3/OTP 28, Phoenix 1.8.16, LiveView 1.2.13 и
ecto_sqlite3 0.26.0 в lockfile. `asdf exec` обходит конфликт Homebrew PATH.
Приложение имеет локальный вход, регистрацию проектов и backend API для хранения
spec identity, точного source text, append-only revisions и pinned task. Исходный
Git checkout не меняется. SQLite migrations стартуют под application-lifetime owner lock,
WAL инициализируется до открытия пула из двух соединений.

Git spike: 12 проверок, отказ при checked-out target и сохранение failed/dirty
worktrees. Runner spike: 14 проверок, один успешный harmless Codex 0.146.0 run,
Claude 2.1.142 capability probe. erlexec остаётся экспериментом: bounded mailbox,
независимый EOF и очистка всех потомков не доказаны. На историческом checkpoint006 coding runs ещё не были включены;
текущий ручной Codex проход описан в007b ниже. Bootstrap и проекты не зависят от выбора runner и были завершены
при открытом Phase 0 gate. BOSS-002b проверен 13 новыми тестами, включая отдельный
committed Repo restart, конкурентную запись и migration upgrade/down/up.
Markdown/YAML import и список specs добавлены в BOSS-003a, автоматический refresh
и startup rescan — в BOSS-003b. Основа BOSS-004 сохраняет state/version/event одной
транзакцией, проверяет stale commands, возвращает исходный receipt при replay и
сохраняет recovery target. Конкретный Repo PID закреплён на всю команду; смена
зарегистрированного Repo не переносит остаток операции в новый pool. Task events
неизменяемы; rollback миграции отказывается терять уже записанную историю.
BOSS-005 добавляет пять колонок, project-scoped task drawer, pinned/selected/latest
revisions и последние 50 events из одного согласованного DB snapshot. URL хранит
выбор; refresh, Back/Forward и reload его сохраняют. Source остаётся escaped text.
Poller и ручной Sync используют один importer, фактические
scans сериализованы SQLite. PubSub публикует только после завершения транзакции.

Application tests (181 passed, 1 Linux-only skipped) и compile/format проверены
после BOSS-006 на macOS. В BOSS-004 добавлены 13 policy + 7 context + 7 real-pool tests:
они проверяют
таблицу отказов, replay/CAS, rollback и restart. Positive run/check/review/integration
evidence на том checkpoint ещё не производилось: переходы, включая approved/done, были закрыты и не
принимают caller-provided evidence. Полная проверка commit-bound evidence остаётся
за соответствующими рабочими проходами 006–016; контракт —
[TASK_WORKFLOW.md](../docs/TASK_WORKFLOW.md).

Assets.deploy повторно прошёл в BOSS-005. Browser подтвердил три карточки,
keyboard/Escape/focus return, URL revision history/reload, refresh при edit/rename/
missing/restore и отсутствие page overflow на 320/768/1024/1440 px. Исправлена
рассинхронизация focused SELECT при Back/Forward. Startup rescan/offline edit
проверены в 003b. В IAB снова появилась прежняя MutationObserver error без source
URL; атрибуция остаётся открытой. Другие браузеры не проверялись. Следующий
продуктовый проход — BOSS-007, production runner; его reliability gates остаются открыты.
BOSS-006 проверяет только локальные metadata/status по явному Detect agents:
Codex 0.146.0 и Claude Code 2.1.142 распознаны в browser smoke. Configured не равно
provider-ready, help flags не доказывают working adapter; usage остаётся Unknown.
Один supervised scan, time/output bounds, private scratch cwd, fixed argv и
redacted diagnostics. 17 новых backend + 5 UI tests, production assets и browser
keyboard/reload/320–1440 px проверены; нет model calls и credential-file reads.
Контракт и границы: [AGENT_DETECTION.md](../docs/AGENT_DETECTION.md).
Committed Repo restart и полный owned-server restart с offline edit проверены.
Linux, release packaging и end-to-end agent→review→integration остаются открыты.
Конкурентные repositories исследованы как source; их приложения и suites не запускались.

BOSS-007a выделен в отдельный fixture-only transport experiment:
[spikes/transport/README.md](../spikes/transport/README.md). Два bounded demand
reader проверяются отдельно от будущей process-tree ownership. Нельзя считать
закрытие pipe настоящим EOF или выводить сигнал из одного integer exit status.
Следующий gate — lifecycle: cleanup после выхода leader, backend/helper death,
подтверждение ownership/cleanup до retry и committed launch-intent recovery.
Exile/NetRunner source pinned; новый xerj index update отказал до записи из-за
95% disk flood-stage. Старые datasets доступны; новые источники читаются через rg.

Ключевые проверки до выбора runner: потеря backend после spawn до записи PID;
потомок, переживший родителя; stderr flood; invalid/oversized JSONL; долгий тихий
run; auth/quota error без бесконечного retry. До integration: target drift,
checked-out target, dirty checkout, конфликт и падение checks после публикации.

## BOSS-007b — ручной Codex запуск

Добавлены native macOS process-group guardian, durable admission/replay/recovery,
проверяемое создание Git worktree, bounded Codex JSONL и Start/Stop в task drawer.
Это первый ручной проход, отдельный от task workflow: завершённый CLI не даёт
Done, checks/review/integration evidence. Контракт и ограничения —
[MANUAL_RUNS.md](../docs/MANUAL_RUNS.md). Исторические ограничения 007a выше
относятся к Exile spike; новый guardian проверяется в application suite.
Следующий проход — проверяемые checks на retained workspace и привязка результатов
к конкретному Git commit, затем независимый reviewer. Linux/release и безопасное
разрешение interrupted quarantine остаются открыты.

## BOSS-013a — явные проверки результата

Первый checks producer хранит source run, pinned spec, config hash и candidate SHA.
Пользователь явно задаёт команду; BOSS создаёт отдельный snapshot без изменения
исходного run и проверяет неизменность Git tree после завершения. Это ручной
receipt, не task transition или независимое review. Верификация, ограничения и
точный следующий шаг фиксируются в todo/worklog; контракт — MANUAL_CHECKS.md.

## BOSS-014a — ручное review проверенного commit

Отдельный свежий Codex reviewer получает сохранённый spec, полный base→candidate
diff и check receipt. Read-only sandbox, строгий JSON-отчёт, неизменность candidate
и общий Stop/recovery отделяют model assessment от workflow approval.
Refined plan, raw test output и автоматический fix-loop пока отсутствуют;
полный BOSS review gate не заявлен. Контракт — [MANUAL_REVIEWS.md](../docs/MANUAL_REVIEWS.md).

BOSS-014a проверен на local main b365058:293 application tests passed/1 Linux skip,
native CLI fixtures и browser smoke. Следующий проход возвращается к BOSS-011:
сохранённый typed Architect plan с критериями, без изменения original spec.
Только после полного набора producer evidence открывать workflow/fix-loop gates.

## BOSS-011/014b/016a — управляемый Codex workflow

Добавлен минимальный последовательный путь: typed read-only Architect plan,
реализация, immutable snapshot, заданные пользователем checks, независимый fresh
review и до трёх циклов исправления. Fix начинается от отклонённого commit;
review получает исходный spec, plan/criteria, полный diff от original base,
полные bounded check output/receipt и предыдущую обратную связь. Raw output
существует только в памяти. Исходный spec и старые worktree сохраняются.

Готовый результат ждёт ручного Integrate. Первый вариант — fast-forward точного
reviewed SHA при неизменном target, без checkout пользователя на этой ветке.
Сохранённый intent, резервирующий worktree, expected-old-SHA CAS и postchecks
предшествуют Done; собственный checkout затем detach с сохранением файлов.
После публикации ошибки не откатывают target. Unknown receipt/Repo loss дают
quarantine без restart/retry. Stale approval не переиспользуется.

Область включает shared delivery migration/context/task events/Manager,
независимые pipeline/Git/UI writers и связанные regression tests. Это осознанное
объединение зависимых producers для полного пользовательского результата, а не
реализация DAG, Claude, двух worker или divergent integration queue. Эти задачи,
Linux/provider/release acceptance и безопасное снятие quarantine остаются открыты.
Контракт: [MANAGED_DELIVERIES.md](../docs/MANAGED_DELIVERIES.md).

## BOSS-015a — зависимости перед явным запуском

Первый проход BOSS-015 добавляет проверку готовности без автоматического scheduler
или расширения concurrency. `depends_on` из pinned source задаёт до 32 уникальных
explicit IDs в своём проекте. Исходник уже неизменяем и сохранён, поэтому отдельная
таблица edges и backfill не нужны. Текущий filename не используется как alias.

Новые manual/managed starts проверяют bounded reachable graph внутри admission
transaction: только Done удовлетворяет dependency; missing/invalid/cycle/limit
отказывают до записи run/delivery/event. Replay имеет приоритет. Drawer показывает
причины и ссылки на известные задачи, используя pinned revision, а не открытую
в селекторе. При ожидании task state не меняется автоматически.

Отдельно остаются explicit revision adoption, DAG scheduler, два worker и
divergent integration. Изменение latest source пока не исправляет ошибку в
прикреплённом snapshot. Контракт: [TASK_DEPENDENCIES.md](../docs/TASK_DEPENDENCIES.md).

## Explicit task revision adoption

Новая исходная revision принимается отдельной командой после просмотра source.
Одна immediate transaction проверяет task version/target ownership/idle history,
сохраняет old+target receipt, меняет title/pin, сбрасывает task в New и отменяет
неинтегрированный Ready result. Done, active/unknown cleanup и незавершённый
integration intent блокируют adoption. Старые manual checks/reviews продолжают
использовать свои parent snapshots. Подробности: [TASK_REVISIONS.md](../docs/TASK_REVISIONS.md).

## BOSS-012a — Claude как независимый reviewer

Managed workflow сохраняет reviewer Codex/Claude при admission и не позволяет
сменить его через replay. Codex продолжает plan/implement/fix; manual flow прежний.
Claude получает полные сохранённые evidence через stdin без model filesystem/shell
tools в private scratch cwd. Terminal structured output валидируется отдельно от
exit/EOF/cleanup и exact candidate. Permissions Claude не выдаются за OS sandbox;
managed host startup policy остаётся внешней границей. Контракт:
[CLAUDE_REVIEW.md](../docs/CLAUDE_REVIEW.md). Реальные provider calls — отдельный opt-in;
Claude implementer, scheduler/two-worker и divergent integration не входят в 012a.

## BOSS-015b — явная очередь и два managed worker

Queue workflow сохраняет UUID, source revision/task version, reviewer и checks
до effects. Atomic claim связывает заявку с delivery; replay и Cancel не создают
второй запуск. Bounded rotating sweep ждёт Done dependencies и свободного места.
После restart незапущенные заявки становятся Paused и требуют Resume с прежними
параметрами. Pending заявка блокирует другой Start и source adoption той же задачи.

Manager держит максимум два managed worker до фактического EXIT; manual work и
integration остаются эксклюзивными. Unknown cleanup можно сохранить при работающем
соседе, но он блокирует новый запуск. Stop адресует отдельного live owner; Repo loss
останавливает обоих. Рабочие каталоги и private indexes различаются. Общие родительские
директории создаются с повторной проверкой типа при конкурентном mkdir.

Typed file scopes ещё отсутствуют; предсказание пересечений не заявлено. В проходе
015b другой старый candidate после публикации соседа требовал нового workflow;
016b добавляет отдельную merge/check/review цепочку. Автоматический rebase,
настройки числа worker и реальные provider acceptance остаются отдельными проходами.
Контракт: [WORKFLOW_QUEUE.md](../docs/WORKFLOW_QUEUE.md).

## BOSS-016b — интеграция при изменившемся target

Явная Integrate сохраняет исходное одобрение и pin текущего target. Новый
двухродительский merge candidate проходит сохранённые checks и свежий выбранный
reviewer; публикация разрешена только этой новой цепочкой evidence. Все этапы
остаются `integrating`, сохраняя глобальную эксклюзивность. Новый drift, конфликт,
отклонение review или failed checks останавливают попытку без повторного запуска
и без отката target. Неизменившийся target сохраняет существующий fast-forward.

Git helper:34 native Git/workspace tests и mutation guard. Контекст/протокол/pooled
persistence:31 tests; новые native merge lifecycle + LiveView:30; combined queue,
protocol/Git integration:19. Независимый review проверил исходники и SQL; браузерный
проход завершил две задачи через FF и свежий merge до Done. Полный общий прогон:
510 passed/1 existing Linux-only skip,seed798224,816.5s. Реальные provider calls,
автоматическое исправление merge-конфликтов и packaging остаются открыты.

## BOSS-015c — file scopes и настройка capacity

Сохранённый глобальный лимит1–3(default2) согласован между Manager, admission и SQL.
Настройки обновляются по ожидаемой версии; уменьшение ниже числа живых workers
отклоняется. Typed plan содержит file_scopes: null или bounded literal file/directory
paths. Старые планы остаются unknown. Первый implement-step атомарно закрепляет
scope до Ready/terminal; planning-only peers не блокируют друг друга. Пересечение
ожидает без новых записей или model calls, с работающим Stop. Неизвестные и
неполные прогнозы не гарантируют отсутствие конфликтов. Проверки:
[todo.md](todo.md), контракт [WORKFLOW_QUEUE.md](../docs/WORKFLOW_QUEUE.md).

## Autopilot — весь текущий Backlog последовательно

Явный Start сохраняет полный набор присутствующих New задач (до 256), pinned
revision/version, checks, reviewer и UUID. Один workflow проходит plan, implement,
checks, исправления и review; затем существующая exact-SHA integration с postchecks
доводит его до Done. Независимая задача может начаться после локального сбоя
с подтверждённой очисткой до интеграции. Готовность зависимостей
может менять порядок; новые импорты и Failed задачи автоматически не добавляются.

Pause позволяет текущему workflow дойти до approval, затем запрещает интеграцию и
следующий запуск. Stop адресует live worker и отменяет остаток batch. Restart
приостанавливает незапущенную работу; неизвестные последствия не повторяются.
Неполный batch, изменившийся Backlog, занятый target, сбой интеграции и неизвестный
cleanup дают явный отказ. Ручная Queue сохраняет прежнюю семантику.

Кнопка Autopilot находится рядом с Sync specs; панель показывает сохранённые задачи
и переходы, drawer — plan, проверки и review. Контракт: [AUTOPILOT.md](../docs/AUTOPILOT.md).

## BOSS-017a — авария backend и видимое восстановление

Расширить существующие Repo-loss проверки настоящим SIGKILL отдельной BEAM VM:
во время implementation и после публикации перед финальным postcheck receipt.
Новый экземпляр приложения должен удержать историю и worktrees, пометить неизвестный
исход, приостановить Autopilot и не повторять CLI или публикацию. Только собственные
временные Git/SQLite и конечные тестовые CLI; пользовательский сервер не является fixture.

Исправить подтверждённые ошибки UI: после coordinator-only restart сохранённые
Interrupted/Paused должны дойти до открытых страниц; вложенная или откатившаяся
транзакция не может сообщить о committed success. Отказ Autopilot должен учитывать
paused ownership и unknown cleanup, без совета просто подождать. Автоматическое
снятие quarantine не входит в этот проход. Контракт: [RECOVERY.md](../docs/RECOVERY.md).

## BOSS-017b — незавершённые этапы и сохранённый Ready

Расширить native crash acceptance на plan/check/review. Валидный файл отчёта и
терминальное событие CLI без exit/EOF/cleanup не дают одобрение. Отдельный сценарий
завершает workflow до Ready, аварийно останавливает backend и проверяет сохранность
точного review/check/candidate. До явного Resume интеграция запрещена, включая
сохранённый UUID; после Resume неизменившийся target получает исходный approved SHA
и обязательный postcheck без повторного model call. Это проверка существующего
контракта; автоматическое снятие quarantine и повторение interrupted stages не добавляются.

## BOSS-017c — Git изменился во время остановки BOSS

После настоящего backend kill в Ready изменить только тестовый Git: candidate tree,
candidate ref, линейно продвинувшийся target или переписанную историю target.
До явного Resume старые receipts и UUID должны оставаться неизменными, без новых
процессов. Изменённый candidate и переписанный target должны блокироваться до новых
checks/review. Продвинувшийся target требует отдельного merge с родителями
`[target, original candidate]`, свежими checks/review и публикацией только нового
проверенного SHA. Сохранить прежнее одобрение и пользовательский checkout.

## BOSS-018a — подготовка macOS release candidate

По запросу пользователя перейти к упаковке0.1.0-rc.1 и проверке готовности релиза.
Собрать OTP archive с ERTS, native guardian, assets и миграциями; проверить запуск
распакованного пакета и устранить внешние Homebrew library paths. Сохранить notices
и факты сборки. Устранить найденные dependency advisories, выполнить полный набор
application tests и подготовить macOS CI/инструкции установки и обновления.
Пользователь выбрал Apache-2.0; полный текст хранится в LICENSE и включается в пакет.
Публичная публикация, signing/notarization, чистая машина, реальные
provider calls и Linux execution требуют собственного подтверждения, а не нового
названия для незакрытого gate. Контракт: [RELEASE.md](../docs/RELEASE.md).

## BOSS-018c — явная подготовка подписанного macOS пакета

Проверить доступность GitHub/Developer ID без remote writes, подписания и provider
effects. Подготовить отдельный opt-in шаг: исходный tar неизменяем, каждый native
image получает один Developer ID Team и runtime flags, только BEAM получает
allow-jit. После строгой проверки и packaged smoke создать подписанный UDZO DMG.
Нотарификация, staple/Gatekeeper и clean-machine проверяются отдельно; частичный
результат и timeout не становятся успешным релизом. Fixture tests проверяют сам
шаг без приватного ключа, а не заменяют реальную signing/provider acceptance.
Локальный merge6a29dac проверен4 fixture tests, AST и CI YAML; runtime/dependency
tree не изменён. На момент этого fixture increment реальная Developer ID подпись
ещё не выполнялась; последующее подписание CI-пакета записано в018d ниже.
Нотарификация остаётся отдельным открытым этапом.

## BOSS-018d — опубликованный RC и ограниченная provider acceptance

Пользователь разрешил отдельную RC-ветку/draft PR/CI и один реальный Codex workflow
до7 CLI вызовов/10минут. Remote main/site сохранить. Использовать проверенный
распакованный archive, новый repository/data/TMPDIR, реальный выбранный CLI account,
сохранённый check и независимый review. Счётчик вне model-writable paths, общий
deadline и прямой Stop защищают бюджет; terminal failure не даёт нового paid retry.
Сохранять только sanitized receipts/SHAs/usage и проверять actual target/Done,
checkout пользователя, cleanup и точную идентичность CI head/merge/artifact.

## Cuckoding marketing site — 2026-10-29

Separate static GitHub Pages presentation in site/ for the current BOSS restart.
User-directed satire pairs original robot-resort artwork with truthful workflow
information. Dependency-free HTML/CSS/JS, responsive layouts, native FAQs,
interactive illustrative workflow and bounded reduced-motion-aware parallax.
Deployment remains main-only with a site-only artifact. See docs/SITE.md and
.worklog/2026-10-29-marketing.md; this is not runtime/release acceptance.

Publication completed after explicit website-only authorization: commitdcdb0a3,
GitHub Pages run40939216125,9 exact HTTPS resource matches and live browser smoke.
The public application history remains based oncc71b4f; local BOSS changes were
excluded. Future website-only updates must retain this publication boundary.

The Deus Machina gallery extends the satire with laptop offerings and human
power generation; the footer credits Austin, Texas. Publish these site changes
from current origin/main with an explicit path allowlist, excluding local BOSS
history and task/worklog documentation.

Deus Machina publication verified: public45e83e3, Pages40947674513 passed,
13 exact HTTPS resources and live browser smoke. Only seven website/artwork
documentation files were published; local BOSS history remains excluded.

### BOSS-018d acceptance snapshot — 2026-10-29

Frozen RC head1ef9f9533896465669ed32ed7d2083acfdc292e1 passed CI40980336307:
594 application cases,1 skipped, all package/smoke/upload gates. Tested merge and
BUILD_INFO5cbe5906d32f667613e9a00572ba287f17a0cd39 have the same complete tree.
Actual downloaded CI tar passed independent closure/license/provenance review and
host smoke. Approved Developer ID signing produced a DMG and passed signed-payload
smoke; independent strict signature/mounted-payload review approved the exact DMG.
Keep notarization, staple/Gatekeeper,
clean-machine, fresh provider and Linux acceptance as separate open gates. No paid
workflow repeat or stable release/tag. Detailed receipts: docs/RELEASE.md and
.worklog/evidence/2026-10-29-release-acceptance.json.

### BOSS-018e — notarization credential preflight

Owner authorized one upload of the exact signed DMG266d4abd…03043 and supplied a
Keychain profile. Read-only notarytool history returned exit69/missing profile;
no submit/upload occurred. Keep the signed image unchanged. Resume the already
authorized upload after the owner configures the selected profile or gives its
correct existing name; never infer it from the signing identity/account name.
Persist exact-hash intent and submission ID before polling. Accepted, copy-only
stapling/validation, Gatekeeper and clean-machine acceptance remain distinct.

018e continuation: owner confirmed the earlier name belongs to Apple Account's
App-Specific Passwords list. Generated value entry was reserved for private user
Terminal; the third guarded setup subsequently exited1. The latest explicit
profile name remains unresolved in both service and Terminal contexts. Obtain only
its safe save-confirmation line or separate Keychain location, then revalidate
actual authentication before the unused authorized upload.

### Local package/run and checked-out-target recovery — 2026-10-29

Clean source3d2a249 was packaged with the retained secure runtime; unpacked-release
smoke passed. The local macOS27/arm64 archive and independent port4001 launch use
fresh private data, preserving the occupied old server/data. No new signing,
notarization or provider workflow. Evidence: `docs/RELEASE.md` and worklog JSON.

The reported Autopilot blocker was the registered project's clean main checkout.
An explicitly authorized switch to a new observer branch at the same commit freed
main without moving its ref or changing files. The packaged integration preflight
then returned `:ok`. A blocked batch requires a new user Start; recovery does not
restart agents or change task receipts. Runbook: `docs/AUTOPILOT.md`.

### Autopilot readiness follow-up — 2026-10-31

Port4001 and packaged integration preflight remain healthy; no fresh workflow has
started since the branch repair. Legacy failures came from candidate build output
without ignore rules; the current saved-check prompt and diagnostics already
cover this refusal. Preserve the receipts and require a fresh explicit workflow.
README now matches recorded secure-runtime packaging/signing evidence and links
check-integrity setup. No new application change or provider acceptance claim.

### Autopilot — lost Start reply and available Stop

A lost admission reply must not leave Stop disabled after the exact committed batch
is loaded. Reconcile UUID/project/tasks/check config/reviewer in the current read,
then clear uncertainty and renew the next Start UUID. Preserve mismatched/null/
stale reads and other uncertain actions. Drain refreshes held during the action;
confirmation is read-only and never creates a second request or provider effect.


### Packaged check startup — original host PATH

The new owner-started workflow stopped before review because every host Mix check
launched the bundled private erl and looked for a missing package boot file.
Preserve the exact incoming PATH before the VM starts and restore it before BOSS
starts tool discovery/workers. Verify via a fake host Mix->erl package regression
and a fresh copy of the actual pinned candidate; never mutate its old evidence,
change the selected toolchain, extend the retry budget or restart paid work.


### Live acceptance — task1 before remaining Backlog

Owner explicitly authorizes a fresh task1 workflow through verified Done, followed
by Autopilot for the current remaining Backlog. Keep saved Codex/mix test inputs,
three-cycle bounds and all candidate/review/publication/postcheck receipts. Start
the new batch only after task1Done. With browser token unavailable, the owner-local
console admitted one workflow through the same public APIs/Manager; IAB observation
still requires token entry. No provider/account substitution or direct state edits.

Actual attemptc3bb4a6d completed three implementation/check cycles and one review.
The final candidate03e93ae0 passed saved checks, but independent review rejected
four of14 criteria. Task remains Blocked; no publication/postchecks/Done and no
Backlog admission. Preserve the retained workspaces and unchanged targetmain;
another paid workflow needs a new explicit Start, not an operator retry.

### Explicit retry after a rejected review

An owner-authorized retry creates a new delivery UUID pinned to the exact rejected
review and its committed terminal task event. Keep the original specification,
base, checks, reviewer and acceptance strings. A real new plan receives the old
plan/report and full original-base diff; fresh retained-candidate snapshot/check
stages supply complete transient output before fixes. Implementation starts from
that verified tree. Preserve old rows/workspaces and the three-cycle/twenty-stage
limits; an unchanged repeated failure halts without another automatic fix.
No approval is inherited. The same exact-SHA integration/postcheck gates still own
Done and subsequent Backlog admission. Current implementation has fixture/SQL and
private-copy migration evidence; full suite/package/live retry remain pending.

## Task1 retry acceptance outcome — 2026-10-31

The second authorized workflow ended Failed before final review: the last model
cycle vendored dependencies and exceeded the unchanged complete-review input
limit. Its passing check does not authorize publication. A separately reviewed
compact repair draft c079887 passed46 tests, fresh-checkout dependency setup and
a private real-PostgreSQL Oban receipt/restart/migration probe. It remains an
external candidate, not managed approval. Task1Failed/version40 and45New remain;
no Backlog batch or additional provider workflow was started.

A fresh workflow must produce its own pinned plan/check/review/publication and
postchecks. Current review retry only admits Blocked with a final rejected review;
it cannot resume Failed-before-review or promote an arbitrary external branch.
Preserve the tested draft and old history while choosing that explicit next path.

## Candidate retry after a failed final review setup

A new explicit workflow pins the operator-selected commit separately from the
historical rejected review. It preserves the prior acceptance criteria, performs
fresh checks and review, and uses ordinary integration and postchecks. Local
source builds use the foreground `bin/build` entrypoint.

## Documentation to Autopilot

Add a documentation project and start its planner from the project page.
Read the pinned code and committed Markdown with Codex, validate typed tasks
and dependencies, and atomically hand them to the existing sequential queue.
A default local publication branch keeps the user's checkout available.

## Workflow attention

Persist actionable task notes for terminal stage and review outcomes, and
announce changed attention versions on connected boards. Allow one typed
planner clarification before implementation for sources without a deliverable
or with a missing owner decision.


## Autopilot continuation after a task failure

Keep terminal task receipts and skip only pre-integration Failed, Blocked and
Needs input deliveries with verified cleanup. Run independent tasks in the saved
batch, enforce Done for dependencies, retain the intake base until verified
publication, and report partial completion once no runnable items remain.

## Marketing and application visual alignment

Refresh the public site's autonomy story and add three satirical office images.
Carry its paper/ink/sage/peach palette, editorial typography and restrained motion
into application navigation, project setup, agent discovery, board and task drawer.
Preserve controls, native focus and evidence semantics; verify responsive layouts
and connected LiveView behavior. Publish only the website path allowlist from the
fresh remote baseline, independently of local application integration.


## Catalog routing and recovery after shared failures — 2026-11-03

The source-launcher project had43 recent deliveries fail before implementation:
the fixed Sol6 and Astra6 calls both exited1, while installed CLI metadata listed
supported5.6 models. The historical receipts cannot identify the exact upstream
error. New routing2 discovers and pins visible supported roles before inference,
keeps generic errors distinct from model unavailability and preserves old routing.
A shared catalog/provider/startup failure stops the batch before another task.
A fresh explicit Start snapshots eligible unfinished tasks, including old failures,
without rewriting their evidence. Recovery still requires actual changes, checks,
independent review and exact-commit publication before Done.

Acceptance covers native finite model handoff, a failed implementation with semantic
exit0, direct Stop during catalog discovery, SQL guard bypass attempts, and two
Failed tasks reaching Done with a rejected first candidate and alternate implementer.
See the November3 worklog for command results and separate live activation evidence.

## Recover documentation imported as task cards — 2026-11-03

Project1 contains a documentation bundle, but specs mode imported46 Markdown files
as tasks, including agent skills and operating instructions. Add explicit idle
conversion to documentation mode with an immutable snapshot of reference history.
Preserve every old task/revision/event/receipt, reject new execution against
references, and namespace generated task identities and dependencies. Conversion
has no model effects; a separate authorized Start uses the existing planner and
sequential managed execution. Verify pooled SQL constraints, UI unknown-outcome
replay, native generation/repair/publication and historical migration compatibility
before local integration and live activation.


Текущий приоритет: задача47 должна дойти до проверенного Done. После подтверждённого
запрета сети в sandbox вводится сохранённая политика доступа только для новой
попытки реализации. Повторный запуск использует её сохранённый checkpoint; таймаут
проверки остаётся неполным свидетельством и служит только диагностике. Старые
Failed, лимиты, исходные критерии и требования публикации не переписываются.

### Project child environment — 2026-11-04

Isolate launcher-owned MIX_ENV/PORT/PHX_SERVER/BOSS_DATA_DIR from project child
processes while preserving explicit child environment overrides and host PATH.
Reproduce with the production process runner and a dependency-free Mix project;
verify Stop/cleanup, checks and model runners. Activate only after independent
review and a verified single dev reload or safe idle-instance restart, then continue
the retained task47 code.

### Explicit provider-capacity continuation

Keep the shared provider stop. An explicitly requested retry can preserve work
from a clean, typed rate-limit failure during implementation. Pin the new policy,
original task event, plan, implementation workspace and source receipt before
capturing it. Run the saved check and model diagnosis before repair and retain
the original review, publication and postcheck gates. Prove the native sequence
through Done with finite fixtures before continuing the real task.

## Multi-agent roles, autonomy v1 integration closure, and 0.1.0-rc.2 status — 2026-11-18

- Six-CLI detection/authorization/model catalogs (`Codex`, `Claude Code`, `Cursor
  Agent`, `Hermes`, `Pi`, `OpenCode`) and permanent `Reviewer` / `Implementer` /
  `Analytic` role bindings persisted in SQLite; managed execution, intake,
  diagnosis and independent review support `Codex`, `Claude Code`, `Cursor Agent`
  and `OpenCode`.
- Autonomy v1 closes remaining integration owner-stops: conflict repair from
  current target, rejected merge-review repair, up to two clean target-drift
  retargets, rewritten-tip merge via `--merge-base=<saved base>`, one-shot
  postcheck repair on top of a published commit, and managed unknown-cleanup
  quarantine release after worker exit (or before fresh Autopilot admit).
- Migration `20261118120000` and `ExecutionRetry` / `Deliveries` complete
  non-Codex retry parity (`model_profile: nil` on real non-Codex `:implement`
  steps, SQL trigger role-pinning across `reviewer`/`implementer`/`analytic`,
  and mixed non-Codex `Implementer` + Codex `Analytic` catalog routing on
  `:resolve`).
- `0.1.0-rc.2` (`e757fa1`) passed 910 application tests (1 Linux skip), isolated
  OTP `28.5.0.8` / static OpenSSL `3.5.9` build, unpacked smoke, Developer ID
  signing + signed-payload smoke, and a one-task live paid Codex `0.166.0`
  Autopilot run (`~106s` to verified `Done`).
- Remaining open gates to finish v0.1 public release:
  1. Rebuild/sign clean `0.1.0-rc.2` after latest `main` commits, configure a
     local `notarytool` Keychain profile (`BOSS-018e`), submit once -> `Accepted`,
     and staple/validate a copy.
  2. Quarantined clean-machine macOS acceptance without Gatekeeper bypass.
  3. Remote CI verification on final `rc.2` head and opt-in multi-task /
     documentation-intake / non-Codex live provider measurements.
  4. Linux native process guardian, release packager and desktop `zenity` smoke.

## Greenfield documentation delivery

A documentation Start authorizes a specific loop setting and executable check. The final acceptance task follows every planned task and verifies the original brief on the published commit. Specs-mode feedback preserves the owner’s Markdown. See the [architecture and executable acceptance cases](../docs/ARCHITECTURE.md#acceptance-evidence).

The [Paradev comparison](../docs/PARADEV.md) records the measured Git preflight and Task Prompt changes, plus how Autopilot distinguishes attention, approval and publication.

## Autonomous peer review and repair

Carry a rejected criterion from the reviewed commit through diagnosis, replacement implementation and fresh review. Verify the saved check and the completed brief against the publication. Preserve the selected runners, historical model policy and finite repair budget.
