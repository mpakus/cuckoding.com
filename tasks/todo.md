# BOSS — задачи

## Текущий приоритет: автономное разрешение проблем — 2026-11-02

- [x] Зафиксировать версию модельной политики до эффектов, включая очередь и intake.
- [x] Перед обращением к владельцу выполнить разбор вопроса другой моделью.
- [x] После неудачи передать сохранённые выводы и проверки новому исполнителю.
- [x] Проверить смену моделей, неизменность критериев, Stop и старые заявки.
- [x] Доказать Autopilot question → resolution → implementation → verified Done.
- [x] Независимое ревью, общий regression и локальная интеграция.
- [x] Проверить восстановление intake: сохранённый отказ → другая модель → задачи → Done.
- [x] Расширить восстановление на конфликты интеграции с новым проверенным candidate.
  Автономия 1: конфликт merge-tree сохраняет исходное одобрение, чинит от текущего
  target и публикует только новый проверенный SHA. `merge_integration_worker_test.exs`
  10 passed, seed 1112. Свежий integration review с changes_requested тоже
  уходит на разбор другой моделью и публикует только новый SHA (seed 1116,
  10 passed). Один сдвиг target во время review, если история всё ещё
  потомок базы, вызывает повторный merge (seed 1121, 10 passed). Упавший
  postcheck сохраняет опубликованный SHA и публикует только новый проверенный
  потомок (`merge_integration_worker_test.exs`, seed 1129, 12 passed). Повторный
  отказ postcheck оставляет этот коммит и останавливается. Второй чистый drift
  теперь также делает retarget (`seed 1204`, 14 passed; третий drift
  останавливается), переписанная история мержится с `--merge-base=<saved base>`
  (`seed 1303`), а managed unknown-cleanup освобождается в `blocked`/`group_empty`
  после выхода worker (`seed 1403`).
- [x] Измерить первый реальный автономный проход Autopilot и время владельца
  (`2026-11-15`, Codex `0.166.0`, изолированный проект и БД: `~106s` от Start до
  проверенного `Done`, 0 вмешательств во время прогона).
- [ ] Отдельно измерить multi-task backlog, documentation-intake и non-Codex
  live-provider прогоны (при активном `agent login` / положительном балансе).

Доказательства первого прохода: 20 native recovery tests (seed 1203), два повторных
сценария partial-work recovery после усиления SQL (1204), 15 pooled SQLite tests
(50312), 39 legacy worker tests (2202), сквозной Autopilot fixture (5019).
Это finite fake CLI acceptance; доступность моделей на реальном аккаунте и
скорость автономной работы ещё не измерены. Полный regression (1208):
660 passed, 1 Linux-only skipped. После слияния в main ещё 33 focused checks
прошли с seed 1209; деревья исходников, миграций и тестов совпали с проверенной веткой.

Чекбокс означает проверенный результат. Детали решений — [plan.md](plan.md).
Отмечаем только выполненные acceptance checks; частичный эксперимент описываем отдельно.

## Подготовка

- [x] Прочитать новый BOSS_PLAN.md и текущую ветку без переноса старой архитектуры.
- [x] Проверить RTK/Ponytail и включить постоянный `.worklog/`.
- [x] Зафиксировать 4 reference repositories, SHA и лицензии; добавить отсутствующие.
- [x] Завершить xerj index и проверить retrieval по всем четырём репозиториям.
- [x] Записать source findings, пробелы плана и порядок реализации.

## BOSS-000a — доказать runner до выбора библиотеки

**Зависимости:** подготовка. **Область:** `spikes/runner/`, focused fixtures,
`.worklog/` (до 5 файлов; spike не является новым runtime framework).
**Цель:** выбрать простейший процессный adapter по фактическому поведению.

- [ ] Fake CLI: chunked/invalid JSONL, stdout+stderr, exit!=0, stall и
  descendant cancellation дают точный исход и ограниченную память.
- [ ] Backend crash не даёт ложного success и не запускает новый процесс,
  пока принадлежность старого процесса не выяснена.
- [x] Один harmless Codex run в scratch worktree даёт streamed event и exit;
  Claude capability probe записывает version/flags и не читает auth-файлы.

Эксперимент: `spikes/runner/`, 14 проверок macOS. erlexec пока не выбран для
production: transport mailbox и независимый EOF не доказаны; detached/stubborn
descendants могут пережить остановку. Отмена хранит явную причину, потому что
библиотека может вернуть exit 0. Два первых пункта остаются открыты.

**Проверка:** assert-based spike с timeout, затем opt-in live smoke;
результат и ограничения macOS/Linux записаны отдельно.
**Сбой:** остановить только собственную группу процессов, сохранить данные
диагностики без секретов, не повторять provider invocation автоматически.

## BOSS-000b — Git spike

**Зависимости:** подготовка. **Область:** `spikes/git/`, `.worklog/` (до 3 файлов).

- [x] Scratch repository: два worktree на записанных SHA; исходный checkout неизменен.
- [x] Повторное открытие сохраняет commits; dirty worktree не удаляется.
- [x] Конфликт и target drift блокируют интеграцию; проверяется policy для
  target branch, уже checked out в пользовательской папке.

Доказательство: 12 real-Git tests и mutation checks. Уже checked-out target
отклоняется обычным `git worktree add`; очередь и crash recovery ещё не реализованы.

**Проверка:** настоящие throwaway Git repos, argv arrays, assert-based сценарии.
**Сбой:** сохранить failed worktree; никакого reset/clean существующих репозиториев.

## Checkpoint 0

- [ ] Runner выбран по spike, ограничения записаны, source references найдены.
- [x] Безопасная integration policy сформулирована до реализации очереди.

Независимый bootstrap/project слой готовится при открытом runner gate.
Запуск coding agents в приложении до его закрытия не включать.

## BOSS-001a — Phoenix + SQLite bootstrap

**Зависимости:** Checkpoint 0. **Область:** стандартные файлы `mix phx.new`,
`mix.exs`, lockfile, config, Repo, `.tool-versions`. Исключение по числу файлов:
generator создаёт согласованный skeleton; ручные feature-заготовки не добавлять.

- [x] Совместимый Elixir/OTP закреплён; Phoenix LiveView и SQLite запускаются
  без внешней БД, артефакты приложения лежат в пользовательском data directory.
- [x] Сервер слушает только loopback; restart сохраняет SQLite данные.

**Проверка:** `rtk mix test`, `rtk mix compile --warnings-as-errors`, local boot.
**Сбой:** ясная ошибка конфигурации/занятого data directory, без удаления БД.

## BOSS-001b — доступ к локальному приложению

**Зависимости:** 001a. **Область:** endpoint/router/session/bootstrap + focused tests
(до 5 файлов).

- [x] Browser session проходит локальный bootstrap; mutating endpoints требуют
  session/CSRF; WebSocket проверяет origin; произвольный сайт не может запускать CLI.
- [x] Закрытие вкладки не останавливает backend, повторное открытие восстанавливает UI.
- [x] Opt-in remembered browser reconnects across server restarts. Ordinary and
  fresh browsers still need a valid bootstrap token.

**Проверка:** Phoenix request/LiveView tests и browser smoke чужого Origin.
**Сбой:** отказ в доступе, без side effect. Токены не пишутся в логи.

Одноразовый bootstrap token выводится только в терминал владельца. Request logs
фильтруют token/CSRF/session. Real HTTP/WS probes и IAB login/reopen проверены.
Неатрибутированная MutationObserver ошибка IAB отмечена в worklog; clean-console
и отдельный Chrome/Firefox acceptance не заявляются.

## BOSS-002a — проекты

**Зависимости:** 001b. **Область:** project schema, context, migration, tests (4 файла).

- [x] Принимается только доступный Git repository с проверенным base ref;
  canonical root/common Git directory препятствует дублированию одного repo.
- [x] specs path остаётся внутри выбранного проекта; traversal/symlink escape
  отвергается; unborn repository получает понятную ошибку.

**Проверка:** focused ExUnit с temporary repos, включая linked worktree.
**Сбой:** ошибка changeset без частичной регистрации.

Добавлен минимальный LiveView consumer: список и форма проектов, inline errors,
сброс после успеха. 8 core + 5 UI тестов; реальные browser/restart сценарии.
Это узкое расширение области 002a, а не реализация task board 005.

- [x] Repository и specs выбираются через OS dialog, поля путей read-only.
  Server-side selection нельзя заменить form params; cancel/error сохраняют
  форму. Один диалог, timeout и остановка owned helper при потере caller.
  7 helper tests + 5 LiveView tests; полный application suite — 39 passed.
  macOS browser показал путь, возвращённый настоящим chooser. Автоматический
  выбор/Cancel в окне osascript и Linux GUI acceptance не подтверждены.

## BOSS-002b — spec identity, revisions и task

**Зависимости:** 002a. **Область:** spec/revision/task schemas, Projects context,
migration, domain + durable-pool tests (7 implementation/test файлов).

- [x] Уникальная identity внутри проекта, неизменяемые revisions;
  original text отдельно от будущих plan/refined text.
- [x] Task связан с конкретной revision; explicit ID conflict не сливает задачи.

**Проверка:** schema/constraint tests, rollback и roundtrip после перезапуска Repo.
**Сбой:** транзакция откатывается целиком; существующая history сохраняется.

`Projects.record_spec/2` сохраняет одну observation, `list_spec_revisions/1` читает
историю. 10 domain tests + 3 проверки на отдельной SQLite-базе с реальным pool:
A→B→A, no-op, pin/title, conflicts, rollback, cross-spec FK, immutable history,
8 одновременных вызовов, committed Repo restart и migration down/up. Удаление
каждого из UPDATE/DELETE guards по отдельности было обнаружено тестом.
В 002b завершён backend persistence; чтение Markdown/YAML, rename/delete и UI
добавлены следующим проходом 003a.

## BOSS-003a — синхронизация Markdown

**Зависимости:** 002b. **Область:** importer, parser/dependency, missing migration,
context, supervised workers и ручной Sync UI. Область расширена до 16
implementation/test файлов: отдельные parser/UI writers, общий storage у parent.

- [x] Три `.md` → три tasks; повторный ручной Sync → без дублей.
  Автоматические проверки добавлены в следующем проходе 003b.
- [x] Edit и A→B→A создают корректную последовательность revisions; активный
  snapshot не меняется; delete сохраняет history и помечает missing.
- [x] Rename без ID создаёт новую identity; rename с ID сохраняет её;
  duplicate IDs/нечитаемый файл не вызывают массовое удаление tasks.

**Проверка:** focused importer tests с настоящими временными файлами.
**Сбой:** ошибка файла видна, предыдущая валидная revision остаётся.

19 parser tests, 14 importer tests (ещё один Linux-only пропущен на macOS),
5 real-pool persistence tests и 7 новых UI tests. Complete scan и reconciliation
сериализованы одной immediate-транзакцией; пределы traversal/bytes/parser/worker
проверены. После interrupted outcome UI перечитывает БД. Browser: три specs,
повторный Sync, edit/pinned snapshot, missing, duplicate-ID error/retry, reload;
в текущем IAB прогоне нет console errors/warnings. Source никогда не перезаписывается.
YAML priority/depends_on остаются source-only; board/execution не включены.
Polling добавлен отдельным проходом 003b ниже.

## BOSS-003b — автоматический refresh

**Зависимости:** 003a. **Область:** polling worker, importer no-op/settle,
app/config, LiveView notifications и focused/real-pool/UI tests (10 code/test файлов).

- [x] Изменение `.md` обнаруживается автоматически с debounce; burst событий
  не создаёт дублей и не запускает две одновременные синхронизации проекта.
- [x] Restart делает безопасный rescan, ошибка доступа не считается удалением всех specs.

**Проверка:** timer/import integration tests; интервал вынесен в app config.
**Сбой:** показать проблему и повторить scan с ограниченной частотой.

10 watcher tests + 2 importer regressions + 2 real-pool checks + 5 новых UI tests.
Один owned sweep; интервал 2000 ms после завершения, повторное чтение изменённого
набора через 300 ms. No-op не меняет timestamps. Current worker может закончить
bounded import после остановки только watcher; старый sweep не переходит к
следующим проектам. Application shutdown завершает оба слоя до Repo.
Реальный browser smoke: import/edit/delete/error/recovery без ручного Sync,
затем stop → offline edit → restart → новая revision при прежнем task pin.
Три UI guard mutations и importer settle mutation обнаружены тестами.
IAB сообщил MutationObserver error без source URL; код приложения/bundle и
live_reload/live_view assets такого вызова не содержат, происхождение не установлено.

## BOSS-004 — разрешённые переходы

**Зависимости:** 002b. **Область:** transition module, Tasks context, event migration,
task/event schema, focused и real-pool tests (8 code/test файлов).

- [x] Разрешённые команды и task event сохраняются одной транзакцией;
  устаревшая команда и повтор команды не применяются дважды.
- [x] До появления producers все execution/evidence transitions, включая
  completion, закрыты. Поддельные flags/verdict/evidence не дают approval или Done.
- [ ] Done требует commit-bound evidence; invalid/failed reviewer не даёт approval.
  Положительный путь требует реальных producers из 006–016; пока проверен только
  отказ без них. Источники evidence и полноценный review loop не созданы.
- [x] `ready_to_merge`, cancelled, failed и interrupted не разблокируют зависимости;
  причины attention и разрешённые Retry/Resume определяются явно.

**Проверка:** table-driven transition tests, concurrency/CAS и rollback.
**Сбой:** transaction failure сохраняет последнее подтверждённое состояние;
при потере соединения исход может быть неизвестен — повторить тот же command ID/input.

Основа завершена: 13 policy + 7 context + 7 новых real-pool tests. Все 14 real-pool
tests проходят, включая upgrade/down/up, committed same-file restart, replay,
конкурентные команды и отказ downgrade при сохранённой истории. Отдельная regression
проверяет смену named Repo на копию committed DB: до PID pinning получалась task
без event; после исправления новый pool не меняется. Retry/resume сохраняют pin и
используют saved target; пока доступно только возвращение к `new`.
UI действий/запуск агентов отсутствуют; [контракт](../docs/TASK_WORKFLOW.md).

## BOSS-005 — board и task drawer

**Зависимости:** 003, 004. **Область:** Tasks detail read, board/drawer,
ProjectLive, hook/router/layout и focused/real-pool/UI tests (10 code/test файлов).

- [x] Три specs дают три карточки; все сохранённые states имеют ровно одну колонку.
- [x] Drawer показывает pinned/latest/selected source, current reason и настоящие
  последние 50 events; чужие task/revision не раскрываются.
- [x] URL, Back/Forward и reload сохраняют выбор; background refresh не закрывает
  drawer и не меняет selected revision при edit/rename/missing/restore.
- [x] Keyboard opening, native modal, Escape, возврат focus и горизонтальная
  прокрутка на узком экране проверены в браузере.
- [x] Wrong cached source, stale async results, cancelled reads, storage failure
  и concurrent task/source commits проверены regression tests.

8 detail tests, 1 новый real-pool snapshot test и 10 новых board LiveView tests;
22 focused UI tests вместе с прежними Sync checks. Native dialog без новой UI
зависимости; Markdown остаётся escaped text. Browser обнаружил focused SELECT,
сохранявший revision 2 при Back к pin 1; hook синхронизации прошёл повторную проверку.
Все состояния покрыты тестами, browser fixture использует реальные `new`/`needs_input`.
Execution controls, agent/run/check/review metadata и global light/dark polish
не добавлялись. Прежняя неатрибутированная IAB MutationObserver error сохраняется.

## Checkpoint 1

- [x] `mix test`, compile warnings, `mix format --check-formatted` проходят.
- [x] Три specs, edit, повтор Sync и restart проверены browser smoke в 003;
  недопустимые переходы проверены backend tests в 004.
- [x] Review текущего изменения выполнено; журнал содержит фактические результаты.

Application suite: 181 passed, 1 Linux-only skipped после BOSS-006; последние
отдельные проверки spikes: 12 Git + 14 runner (их код не менялся).
Storage/negative-transition и board проверки Checkpoint 1 выполнены. Ближайший
проход: BOSS-007 production runner с закрытием reliability gates. Positive quality gates BOSS-004 остаются
открыты до реализации producers; это не proof of Done.
Runner reliability продолжать отдельным исследованием.

## BOSS-006 — agent detector и capability probe UI

**Зависимости:** 005. **Область:** detector/metadata process lifecycle, AgentsLive,
Home navigation, application/router и focused fixtures/tests; без DB migrations.

- [x] Detect agents явно проверяет Codex и Claude, показывает path и распознанную
  version; отсутствующий/неизвестный CLI не выглядит готовым к работе.
- [x] Capabilities отражают только advertised help flags. Local auth status
  показывается отдельно от model/quota proof; непонятный ответ остаётся Unknown.
- [x] Нет чтения credential files, model/install/login/doctor команд или raw output
  в браузере/логах. Setup/sign-in guidance ведёт к официальным инструкциям.
- [x] Один scan, ограниченные время/output; timeout/overflow/caller down/shutdown
  освобождают owned direct child. Process-tree guarantees остаются runner gate.
- [x] Loading/busy/partial failure/retry и navigation проверены тестами; реальные
  metadata probes, keyboard/focus и narrow UI проверены в браузере.

17 backend tests и 5 Agents LiveView tests; root suite 181 passed / 1 Linux-only
skip. Реальный macOS browser detect: Codex 0.146.0 и Claude Code 2.1.142, оба CLI
сообщили configured; пять capabilities advertised, usage Unknown. Keyboard,
reload reset и 320–1440 px проверены. Прежняя IAB MutationObserver error остаётся
неатрибутированной. Direct-child cleanup проверен fixtures; descendant/VM crash
гарантии не заявлены. Role assignment, production adapters и запуск задач входят
в следующие проходы. Ближайший шаг — BOSS-007 с закрытием runner gates.

## BOSS-007a — проверка транспорта перед production runner

**Зависимости:** 006 и runner spike. **Область:** отдельный `spikes/transport/`,
fixtures, reference snapshots и документация. Application dependencies/UI не меняются.

- [x] Отдельные bounded stdout/stderr reads и настоящий EOF каждого потока.
- [x] Ранний EOF и уже завершившийся leader не теряют поздний inherited output;
  сохраняется реальный nonzero status без обещания порядка уведомлений.
- [x] Stalled consumer останавливает upstream output без растущей mailbox.
- [x] Stop/timeout отвечают при stalled consumer; forced closure не считается EOF.
- [x] Независимое review, macOS fixture suite, merge/verification/cleanup.

Local main `4f5a317`: 181 application tests прошли / 1 Linux-only skip;
macOS suite: 12 transport tests прошли. При withheld ACKs producer остановился
на 77,824 bytes, четыре sampled mailbox были пусты; при drain от 2 до 8 MiB
stack samples оставались `[20, 8]` words. Это fixture evidence, не whole-VM memory
proof. Независимые reader-failure / Stop-after-EOF / 100 sequential cancelled→binary
проверки прошли; integer exit не классифицируется как доказанный signal.

Производственный BOSS-007 остаётся открытым: process-tree ownership, backend/
helper death, безопасная identity/recovery и committed launch intent пока не
доказаны. Новый Exile/NetRunner source сохранён, но обновление xerj отказало до
записи из-за disk flood-stage; это не подтверждение индексации новых snapshots.
Подробности: [transport worklog](../.worklog/2026-10-25-runner-transport.md).

## BOSS-007b — первый ручной Codex run (macOS)

- [x] Durable admission/replay, pinned revision/base commit before side effects.
- [x] Fresh retained worktree; source checkout and local user edits preserved.
- [x] Native group owner, bounded stdout/stderr, EOF/exit/signal distinction.
- [x] Stop bypasses Manager/DB; requester death does not cancel the worker.
- [x] Restart quarantines unfinished attempts and never automatically relaunches.
- [x] Start/Stop/history/events in task drawer; keyboard/reload/320 px browser smoke.
- [x] Final native backpressure/recovery regression and combined main verification.

Local main9d567cb:238 passed,1 Linux-only skip; compile/format/assets.deploy passed.
Browser использовал только конечный fake CLI: Stop → retained edits и finished →
unverified, source checkout цел. Ни одного model call. Task state остаётся new;
checks, review, интеграция, Done и Linux runner здесь не заявлены. Контракт:
[MANUAL_RUNS.md](../docs/MANUAL_RUNS.md). После завершения этого прохода ближайшая
продуктовая задача — commit-bound checks для retained workspace.

## BOSS-013a — явные проверки immutable candidate

- [x] User command → normalized argv/config hash; общий admission/Stop/recovery.
- [x] Private-index snapshot сохраняет source HEAD/index/files; отдельный commit/ref/worktree.
- [x] Exact clean HEAD/ref/tree до/после command; index flags не скрывают edits.
- [x] Immutable parent/revision/config/candidate и idempotent replay без нового запуска.
- [x] Real-pool checks success/failure/Stop/Repo-loss/migration and UI/browser verification.
- [x] Independent review and combined local-main checks.
- [ ] Archive remaining app-held writer worktrees after Codex releases them.

Без автоматического запуска команд из repo/model и без provider calls. Один
explicit command на попытку; результат относится только к candidate SHA. Task
workflow/check approval/review/integration gates остаются закрыты. Контракт:
[MANUAL_CHECKS.md](../docs/MANUAL_CHECKS.md).

Local main `a42899e`: 264 passed, 1 existing Linux-only skip; compile/format/assets
passed. Browser verified passing checks, dirty-candidate exit-0 failure, reload,
Stop, keyboard and 320px layout using finite local fixtures only. All three merged
branches removed; UI worktree archived. Codex still refuses to archive the clean
snapshot writer and two previous writer worktrees as in use by another task.

## BOSS-014a — ручное review проверенного candidate

- [x] Source research through xerj; pinned source/test patterns and license recorded.
- [x] Explicit fresh read-only Codex request; immutable check/spec/config/candidate pins.
- [x] Bounded strict report, unique criteria and actionable issue coverage.
- [x] Shared Stop/quarantine; actual native fixture success/rejection/drift/Repo-loss.
- [x] Final storage regression, browser scenario and independent review.
- [x] Combined local-main verification, documentation and merged-branch cleanup.
- [ ] Archive two review writer worktrees after Codex releases their active-task hold.

Контракт — [MANUAL_REVIEWS.md](../docs/MANUAL_REVIEWS.md). Это model assessment по
saved spec/full diff/check receipt; refined plan, raw test output, automatic fix
loop, workflow approval и Done не заявлены. Provider calls остаются opt-in.

Local main `b365058`:293 passed,1 existing Linux-only skip (seed36841); compile,
format, assets.deploy and diff checks passed. Browser:approved/rejected report,
Stop after reload, keyboard/focus,320px, source/task preservation. All three merged
review branches deleted. Codex refused archival of both clean/detached review
writers and the three older worktrees as still used by another active task.

Этот исторический проход дополнен managed workflow ниже; отдельные manual
assessments по-прежнему не дают Done.

## BOSS-011/014b/016a — managed workflow, fixes и ручная интеграция

- [x] Typed Architect plan/criteria сохранены отдельно от pinned original source.
- [x] Полные source/plan/diff/check output/receipt/feedback в fresh review; raw output не хранится.
- [x] Исправление от rejected candidate, полный base diff, максимум 3 цикла и остановка повторной ошибки.
- [x] Ready только при matching evidence; ручной Integrate точного SHA, reservation/CAS и postchecks перед Done.
- [x] Освобождение target через detach собственного checkout; source/failed worktrees сохраняются.
- [x] Native real-Git/real-pool fixtures: replay, Stop, drift, checked-out target, postcheck failure, Repo/receipt loss.
- [x] UI: saved plan/report, Start/Stop/Integrate, unknown-request replay, late Stop и следующая задача после Done.
- [x] Итоговая browser/full-suite проверка, local main merge и уборка веток.
- [ ] Архивировать 3 delivery worktree после снятия Codex active-task hold.

Контракт: [MANAGED_DELIVERIES.md](../docs/MANAGED_DELIVERIES.md).
Проверки используют конечный fake CLI; реальные model calls не выполнялись.
macOS, один активный workflow, unchanged-target fast-forward. DAG/Claude/Linux,
divergent merge, automatic crash recovery и packaging пока не включены.

Local main `b4145ea`: root full suite361 passed/1 Linux skip (seed678162),
последние context/UI изменения30 passed (seed298435), combined main37 passed
(seed163005), включая7 реальных Git/SQLite/native integration scenarios.
Compile без warnings, format, assets и diff checks прошли. Browser показал
rejected→fix→Ready→Integrate→Done, повторное открытие, следующую задачу и Stop,
320px/focus. Четыре merged branches удалены. Три новых и пять старых чистых
writer worktree удерживаются Codex; force removal не выполнялся.

## BOSS-015a — готовность зависимостей перед Start

- [x] Strict depends_on sequence, literal project-local IDs and immutable source pins.
- [x] Reachable cycle/missing/invalid/limit detection; only Done satisfies an edge.
- [x] New manual/managed admission checks atomically before effects, after replay.
- [x] Drawer reasons/links and Start guards; unknown request reconciliation retained.
- [x] Focused regressions, independent review, browser/full-suite verification.
- [x] Merge local main, verify combined result and clean merged branches.
- [ ] Archive dependency writer worktrees after Codex releases them.

Один глобальный worker остаётся. Нет новых таблиц, автоматического scheduler,
provider calls или implicit revision adoption. Контракт:
[TASK_DEPENDENCIES.md](../docs/TASK_DEPENDENCIES.md).

Local main `3b2ece2`: full suite 391 passed / 1 existing Linux-only skip
(seed 100342); combined main 47 passed (seed 446152). Compile without warnings,
format, assets and diff checks passed. Browser verified Ready still waits,
Integrate/postchecks → Done unlocks the open dependent drawer, reload, new Start,
Stop, keyboard links and 320px. Three branches deleted. Two clean detached
worktrees remain app-held: Codex refused archive as used by another active task.

## Explicit task revision adoption

- [x] Atomic expected-version command, old/target revision receipt and exact replay.
- [x] Idle-task admission; Ready retirement; active/unknown/integration-intent refusal.
- [x] Historical check/review pins preserved by a constrained migration.
- [x] Explicit source action, immutable pending request, refresh and accessible drawer.
- [x] Focused durability/concurrency/UI tests, independent review and browser verification.
- [x] Combined local-main verification and merged-branch cleanup.
- [ ] Archive adoption writer worktrees.

Local main `21deb31`: full suite 416 passed / 1 existing Linux-only skip
(seed 756580); combined main 46 passed (seed 927416). Compile without warnings,
format, assets and diff checks passed. Browser verified Ready retirement,
dependency repair, two-tab refresh, active/Stop gating, historical checks/review,
reload/old-source selection and 320px/Escape focus. Three branches deleted;
two clean detached writer worktrees remain held by Codex's active-task check.
Restart the running BOSS server to apply the new startup migrations.

## BOSS-012a — выбор Claude reviewer в managed workflow

- [x] Reviewer сохраняется до effects; allowlist/immutable migration, точный replay.
- [x] Fresh-pool upgrade/restart/downgrade/quarantine verification.
- [x] Выбор reviewer, locked request и исторические labels; focused UI regressions.
- [x] Bounded Claude structured stream, native fixture pipeline/Stop and independent review.
- [x] Browser, combined suite, local main merge and merged-branch cleanup.
- [ ] Archive the two clean Claude reviewer worktrees after Codex releases them.
- [ ] Real-provider acceptance (отдельный opt-in).

Codex остаётся planner/implementer/fixer; manual Codex flow прежний. Claude
reviewer получает полные saved evidence без model filesystem/shell tools.
Контракт: [CLAUDE_REVIEW.md](../docs/CLAUDE_REVIEW.md).

Local main4319960: full suite448 passed/1 existing Linux-only skip(seed616578).
Only final account-copy/regression followed; focused root44 passed(seed616639),
combined main44 passed(seed342131). Compile without warnings, format, assets and
diff checks passed. Browser verified Claude rejection→Codex fix→Claude approval→
Ready→explicit Integrate/postchecks→Done, restart/history, Stop, keyboard and320px.
Three merged branches deleted. Both clean detached writer worktrees are retained:
Codex refused archive as another active task still uses them. No provider calls;
restart the running BOSS server for the new reviewer migration.

## BOSS-015b — явная очередь и два managed worker

Контракт: [WORKFLOW_QUEUE.md](../docs/WORKFLOW_QUEUE.md).

- [x] Durable queued/paused request, exact replay, cancellation and source/version pins.
- [x] Atomic dispatch, Done dependencies, bounded fair scan and restart pause/Resume.
- [x] Two managed workers; exclusive manual/integration; unknown-cleanup quarantine.
- [x] Explicit Queue UI, frozen uncertain action/input and persisted history.
- [x] Independent review, native process/SQLite tests, browser and combined full suite.
- [x] Merge local main, verify combined result and remove merged branches.
- [x] Archive the two queue writer worktrees (reused and archived during BOSS-016b).

Combined root suite:483 passed/1 existing Linux-only skip,seed276199,741.0s.
The first full run exposed a test-Sandbox timer leak; the final run includes its
closed-owner regressions. Native acceptance also exposed shared-directory mkdir
races, fixed with directory-only revalidation and independently proven mutation
tests. Browser verified queue/cancel/history, two processes, Stop freeing a slot,
restart pause/Resume, Ready waiting, Done dispatch and refusal after target drift.
Local main447754a: combined queue/native/LiveView lifecycle focus39 passed,
seed803248,38.8s. Compile, format, assets and diff checks passed. Three merged
branches removed. Both clean detached queue writer worktrees remain app-held:
Codex refused archive because another active task still uses them. No force removal.
Restart BOSS to apply the new queue migration; user server/data were not restarted
or modified by this development run.

No automatic divergent integration, typed file-scope prediction, configurable worker
count or actual provider calls in this increment.

## BOSS-016b — current-target merge evidence

- [x] Reference research and isolated two-parent Git candidate with conflict/driver guards.
  Native Git/workspace focus34 passed; independent review and guard mutation verified.
- [x] Immutable merge/check/review lineage and migration guards.
  Context/SQL and fresh pooled upgrade/restart tests:31 passed(seed50302).
- [x] Fresh saved-reviewer validation before expected-old target publication.
  Native Codex/Claude lifecycle + web:30 passed(seed530960); browser2 Done verified.
- [x] Native lifecycle, persistence, browser and combined-suite verification.
  Full combined suite510 passed/1 existing Linux-only skip,seed798224,816.5s.
- [x] Update contracts, merge local main and clean merged branches/worktrees.
  Main86873db:41 focused context/pooled/native queue/LiveView tests passed,
  seed852899,54.4s; compile/format/assets passed. Three merged branches deleted,
  both reused writer worktrees archived and confirmed absent from Git worktree list.

Restart BOSS to apply migration20261027050000. No real-provider calls or remote
publishing were performed. Next development increment:015c typed file scopes and
capacity controls, preserving explicit inputs and integration evidence.

## BOSS-015c — predicted file scopes и capacity1–3

- [x] Bounded typed scopes, legacy/null unknown, native wait before first write.
  Protocol5 passed(seed100900); parser mutation caught and restored.
- [x] Persisted capacity CAS, atomic claims, SQL quarantine/JSON/REPLACE guards.
  Backend21 passed(seed846041), real-pool concurrency/restart included; corrected
  raw SQL probes assert the intended guards, with independent mutation proof.
- [x] Capacity controls, saved predictions, true wait state, live release refresh.
  Full web127 passed(seed929551); browser capacity1→3, overlap wait/release,
  unknown warning, Stop, two-tab sync, reload and320px verified with finite CLIs.
- [x] Peer loss before first write and before a later fix preserves known own cleanup.
  Native lifecycle2 passed(seed11250,11.0s); isolated final native/SQL/pool18
  passed(seed213515,81.5s). Later-fix guard mutation failed, restored rerun passed.
- [x] Complete combined suite, final review and documentation evidence.
  Full535 passed/1 existing skip(seed418426,836.9s); final narrow worker/SQL
  refinements verified separately in native/SQL/pool18(seed213515).
- [x] Merge local main and verify the final combined result.
  Main b7e028a:39 passed(seed151074,77.7s), compile/format/assets/diff passed.
- [x] Delete three merged temporary branches.
- [ ] Archive the two clean detached scope writer worktrees. Codex refused twice
  because another active task still uses them, including after agent completion
  and primary reattachment. No force deletion; retry after its hold is released.

Scope predictions are advisory. Unknown scopes may still overlap; Unicode known
scopes serialize conservatively. Waiting uses a worker slot. No provider calls,
Linux acceptance or automatic quarantine recovery. Migration20261027060000 requires
BOSS restart. Contract: [WORKFLOW_QUEUE.md](../docs/WORKFLOW_QUEUE.md).

## Autopilot — текущий Backlog до Done

- [x] Atomic full-Backlog snapshot, exact replay, bounded dependency ordering.
- [x] Sequential existing delivery → review → integration → postchecks → Done.
- [x] Pause/Resume/Stop, restart pause and immutable SQL ownership guards.
- [x] Prominent project button, frozen uncertain inputs, saved progress and task links.
- [x] Native finite-CLI acceptance: dependency order, two verified Done commits,
  review rejection → repair, selected Stop and preflight refusal before model calls.
  Root3 passed(seed695059,100.7s); combined context/UI/native19(seed715326,105.6s).
  Backend42(seed669880), final Autopilot16(seed179266), full web135(seed411624).
- [x] Complete regression diagnosis, browser acceptance and final documentation.
  Browser:2 Done, review repair, Pause/Resume/reload and320px. Full561/565 passed,
  1 skipped,4 fixture failures(seed887626); after fixture-only fixes all4 reruns
  passed(seed610996), complete web/context/pool152 and upgrade pool21 passed.
  Compile/format/assets/diff passed. Full suite not repeated after fixture fixes.
- [x] Merge local main, verify and restart localhost:4000 with no active runs.
  Main dcf72f9:169 passed(seed352781,113.1s), compile/format/assets passed.
  Backup saved before migration20261027070000; actual project page shows button.
- [x] Delete all three merged temporary Autopilot branches.
- [x] Archive the engine writer worktree during BOSS-017c; app attachment and Git
  inventory confirm removal.
- [ ] Archive the remaining clean detached UI writer worktree. The app still refuses
  because another active task holds it; preserved safely.

The first combined run exposed stale fixture aliases and an incomplete legacy
migration fixture; both are fixed without weakening production gates. Combined
main acceptance passed169 tests. Real-provider calls remain opt-in.
Contract: [AUTOPILOT.md](../docs/AUTOPILOT.md).

## BOSS-017a — backend crash и recovery UI

- [x] Reproduce missing notifications and misleading refusal with10 failing
  regressions(seed290114); fix after top-level commit without weakening quarantine.
- [x] Real-pool rollback/commit/no-op and connected UI verification:59 passed,
  seed898791,10.5s. Manual, managed, queue and Autopilot recovery are covered.
- [x] Actual child BEAM SIGKILL during implementation and after publication;
  restart preserves history/checkout, stops owned descendants and refuses automatic retry.
  New backend2 + manual recovery1 + pooled Autopilot7 passed10(seed580569,35.6s).
  Removing startup pause failed both new tests(seed129180); source restored.
- [x] Independent review, combined focused acceptance and final documentation.
  Broader affected suites195(seed907420,102.9s); combined web/native/recovery173
  (seed675757,46.1s). Browser confirms Manager restart → Paused/Resume without
  reload or provider effects. Full suite not rerun for this increment.
- [x] Merge local main (`9f9042d`) and verify the combined result:53 passed,
  seed175589,40.5s; compile warnings-as-errors and format passed. Local server updated.
- [x] Delete both merged recovery branches; retain clean detached checkouts.
- [ ] Finish archiving the reused writer worktrees once the app releases its hold.
  Engine archived in017c; the older UI checkout is still held. No forced deletion.

## BOSS-017b — interruption versus completed approval

- [x] Kill the actual backend during plan/check/review; preserve earlier evidence,
  reject incomplete approval and retain cleanup quarantine without repeated effects.
- [x] Kill after a complete Ready result; restart preserves its exact report/commit,
  does nothing until explicit Resume, then integrates through existing gates.
- [x] Independent review and guard mutations: three unfinished-stage regressions
  fail with missing receipts; paused integration guard mutation fails the Ready case.
  Restored combined native/persistence18 passed(seed615806,86.8s); format, compile
  warnings-as-errors, Python AST and diff passed. Contracts updated.
- [x] Merge local main (`1e04ef8`) and verify: native6 + persistence11 passed17
  (seed277660,66.1s), format/diff passed; no recovery fixture VM remains.
- [x] Delete both merged temporary recovery branches.
- [x] Archive the clean detached reused engine writer worktree: completed in017c
  after the earlier app ownership hold was released.

## BOSS-017c — offline candidate и target drift

- [x] Native restart after dirty candidate/moved candidate ref: no stale publication,
  model/check rerun or change to the user's checkout.
- [x] Advanced target requires fresh merge/check/review and exact new SHA publication;
  rewritten target history blocks without repeating work or resetting Git.
- [x] Independent review, guard mutation and documentation. Final native10 passed
  (seed130744,168.1s); ancestry mutation caught the extra merge step
  (seed52840,16.4s), production restored. Baseline integration/persistence16 passed
  (seed777880,143.7s). Format/diff passed; no runtime changes.
- [x] Merge local main (`a018a9e`): Ready drift5 passed(seed910197,118.6s), merge
  persistence2 passed(seed485152,0.4s), compile warnings-as-errors/format/diff passed.
- [x] Delete both merged branches and archive the clean engine writer worktree.
  App reports archived; directory and Git registration are absent. No fixture VM remains.

## BOSS-018a — macOS0.1.0-rc.1

- [x] Audit release blockers and official build/runtime contracts. Bandit1.13.1
  advisory findings require1.14.1; npm audit found0 vulnerabilities.
- [x] Update only Bandit lock to1.14.1; Hex audit now reports no retired/advisory packages.
- [x] Assemble ERTS/guardian/assets/migrations with relocated native dependencies,
  notices, platform facts and source provenance.
- [x] Actual unpacked package smoke, isolated restart/durability and no-build-tools runtime.
  Parent clean-tree archive6d84f4 passed auth/assets, native guardian, dump suppression,
  restart/integrity and graceful stop. Production browser board/Autopilot/drawer
  connected without console warnings/errors; owned fixture stopped and removed.
- [x] Full integrated application regression:585 passed/1 skipped(seed329391,1023.8s).
  Independent packaging review approved; archive smoke/guard mutation, compile,
  format, Python AST and workflow validation passed.
- [x] Merge local main41efa84, rebuild clean-source RC and pass final unpacked smoke.
  Main compile/format passed; application/packaging/dependency sources exactly match
  the full-suite tree6d84f4. Artifact/checksum are recorded in2026-10-29 worklog.
- [x] Delete both merged release branches; original parent checkout detached at main.
- [ ] Archive the clean detached release writer. App refuses because another active
  task holds it; preserved without force deletion. No release/recovery fixture VM remains.
- [x] Project owner selected Apache-2.0; canonical root LICENSE and documentation added.
- [x] Remote macOS CI and actual local Developer ID signing completed in018d.
- [ ] Clean-machine/fresh provider acceptance and notarized public distribution.
  These checkboxes do not authorize a tag or further upload/publication.

## BOSS-018b — Apache-2.0 selection

- [x] Add unchanged official ASF Apache-2.0 text; update project/release licensing docs.
- [x] Independent byte-for-byte review and clean-main9596162 archive rebuild.
  LICENSES/BOSS-LICENSE matches canonical ASF text; all36 third-party notice files
  are unchanged. Unpacked smoke and updated SHA256SUMS verification passed.
- [x] Local merge and temporary branch cleanup. No public tag/push/release.

## BOSS-018c — distribution preflight and explicit signing step

- [x] Read-only GitHub/signing inventory and actual native deployment-floor inspection.
  Remote main/site remain the old product; local archive requires macOS27.
- [x] Explicit signing-copy → signed-payload smoke → signed UDZO DMG step, focused
  failure fixtures, independent review and local merge6a29dac. Combined main4
  fixture tests passed0.070s; AST/CI/diff checks passed. No real identity was used.
- [x] Actual approved Developer ID signing/signed-payload smoke for5570d3f;
  independent strict verification of DMG/all26 native files and exact selected key.
- [ ] Notarization Accepted, staple/Gatekeeper and quarantined clean-machine
  download acceptance. Local signatures are insufficient for these gates.
- [x] Complete remote CI acceptance (018d): run40980336307 passed full regression,
  package and unpacked smoke; actual CI archive identity independently verified.
  The earlier bounded packaged real Codex workflow remains pinned to9596162.

## BOSS-018d — approved RC publication and bounded provider acceptance

- [x] Publish separate RC branch and draft PR1 at23061d2; remote main/site preserved.
- [x] Review Git metadata race fix and deterministic dependency proofs:49 related
  cases,640 concurrent adds,14 budget cases/mutations; combined32 passed26.5s.
- [x] Full remote regression at a0b9715:587 passed,1 skipped (872.3s); exact merge
  a9af06b has the same tree. Audits, compile/format and4 signing fixtures passed.
- [x] Correct native runtime source build: isolated OTP28.5.0.8/static OpenSSL3.5.9
  passed107.476s with7 native notices and exact provenance. Builder5 + package9
  focused tests passed; guard mutations caught. Historical signed5570 uses stale
  3.6.3 and is held from distribution. This increment preceded the successful
  combined CI/package acceptance recorded below.
- [x] Reproduce Sandbox UI contention and phase only fixture persistence/reads;
 153 web/real-pool queue/capacity cases and exclusion mutation passed.
- [x] Reproduce final-reap EINTR unknown, retry only within existing deadlines;
 26 process cases, recovery1, mutation and100 stalled runs passed. Original native
 CI syscall cause remains unproven. Combined180 passed25.2s, seed284012.
- [x] CI d8c980c confirms all native lifecycle cases in early and full macOS14 runs.
  Full regression593 passed,1 failed,1 skipped (942.6s); sole remaining failure
  was a fixture completion reply using the default100ms assertion wait.
- [x] CI340 queue receipt waits reproduced with250ms fixture; only2 explicit1_500ms
  waits changed. Terminal-control race reproduced with actualD: retire all controls
  and requirehelperexit0; true81/SIGKILL remainunknown. Combined198 passed26.8s,
  seed223494;200 raw native rounds passed. These focused results preceded the
  successful full CI/package acceptance recorded below.
- [x] Correct the2 capacity completion waits and1 durable admission wait only;
  exact worker matching and1_500ms bounds passed204 related cases, seed720740.
  Controlled250ms delays caught both old waits; diagnostic delays removed.
  All remaining40 implicit waits audited; intentional Stop200ms preserved.
- [x] Retain final full remote CI/package result: run40980336307 passed594 tests,
  1 skipped (765.7s). Early48, runtime-builder5, package9 and signing-fixture4
  passed; audits/format/compile/package/unpacked smoke/upload successful.
  PR head1ef9, tested merge/BUILD_INFO5cbe590, equal whole trees. ZIP/tar digests,
  static crypto,24 arm64/minOS14.0 images and45 licenses independently verified.
- [x] Sign the approved CI archive copy with the selected Developer ID; signed
  payload smoke and independent strict Apple-anchor/25-signature/readonly-mounted
  payload review passed. Exact certificate/entitlements and benign Finder metadata
  verified; normal detach and unchanged DMG confirmed.
- [x] One approved real Codex workflow in an exclusive scratch repository:
  max7 calls/10minutes, verified checks/review/integration/Done or honest failure.
  Passed3calls/100.875s,5/5 criteria, exact target/clean retained checkout,
  user-work unchanged, group_empty. Independent evidence review approved;
  sanitized receipts retained, no automatic paid repeat. This pins original
  archive959; fresh provider acceptance after the Git runtime fix stays open.
- [x] Independent runtime/artifact/signature/evidence review and application source
  integration into local main1ef9. Temporary receipt-fix branch deleted after merge.
- [ ] Archive the clean helper checkouts when their existing app ownership holds end;
  preserve them without force deletion. Final acceptance docs remain local.

## BOSS-018e — authorized notarization preflight

- [x] Revalidate exact approved signed DMG hash and existing submission receipts.
- [x] Run nine read-only checks of five owner-supplied selectors, including user
  Terminal context; all exit69/missing item. Three interactive setups exited1;
  owner reported401. Direct helper verified three TTYs; no raw Terminal I/O read.
  Invoking-user/default-keychain metadata checked; private helper scratch removed.
  No upload, submission ID, staple, signature change or provider call occurred.
- [x] Owner clarified the supplied name is an Apple Account app-password label.
- [ ] Resolve the latest user-named local profile: require its safe save-confirmation
  line or separate Keychain location, then live authentication. Both current
  service/Terminal checks returned69; no further profile guesses or setup retries.
- [ ] Persist exact-hash intent, submit once, save ID and require Accepted.
- [ ] Staple a copy, validate, verify signatures/Gatekeeper and new checksums.
  Clean-machine, fresh provider and Linux acceptance remain separate.

## Следующие рабочие проходы

Детализировать перед реализацией; не генерировать все модули заранее.

| Порядок | Tickets | Зависит от | Проверяемый результат / отказ |
|---|---|---|---|
| 1 | 012: provider acceptance | Claude reviewer 012a | Реальный opt-in проход с сохранёнными provenance/cleanup gates; никакого paid auto-retry. Claude implementer требует отдельной проверенной границы записи. |
| 2 | 017: recovery acceptance | 015c, 016b | Подтверждённый отказ/restart на каждой границе, без повторного платного запуска и без потери истории. |
| 3 | 018: packaging | 017 | Fresh macOS/Linux установка и полный spec→review→integrate проход. |

## Cuckoding marketing site — 2026-10-29

- [x] Original satirical robot-resort/spa artwork and professional static design.
- [x] Responsive page, native FAQs, linked workflow demo and motion controls.
  Browser: 320/768/1024/1440 widths, loaded images, no horizontal overflow,
  four workflow stages, keyboard Enter, hash reload, FAQ and pause/resume.
- [x] Restore Pages main-only/site-only workflow and focused validation.
  Static checker26 references; valid +10 malformed fixtures; motion6 tests pass.
  Independent review approved after hover contrast correction.
- [x] Merge locally and rerun the combined site checks; local main062f537.
  Both merged branches removed; app-held clean writer retained without force.
- [x] Publish only the website and verify GitHub Pages/custom domain.
  Explicit user authorization; public dcdb0a3 has sole parentcc71b4f.
  Run40939216125 passed checks/deploy;9 HTTPS resources match exact bytes,
  live browser workflow/artwork/console passed. No BOSS history pushed.

- [x] Add two Deus Machina/human-servitude scenes and the exact Austin footer link.
  Independent review approved; checker33 references and all6 motion tests pass.
  Browser320/768/1024/1440px has no overflow; readable crops, loaded images,
  all4 images pause/resume together, empty warning/error console.
- [x] Publish and verify the Deus Machina website-only increment.
  Public45e83e3 is one child of dcdb0a3 with exactly7 site/documentation files.
  Pages40947674513 passed; all13 HTTPS resources match; live browser confirms
  loaded art, exact footer, no overflow and empty warning/error console.

## Local build/run and Autopilot target recovery — 2026-10-29

- [x] Clean3d2a249 secure-runtime local archive; actual unpacked-release smoke passed.
  Retained archive16,326,479B/SHAe3e47f22…9be53; no new signature/notarization.
- [x] Independent port4001 launch with fresh private data; unlock HTTP200 verified.
  Existing server/data preserved; no model workflow launched by this operation.
- [x] Inspect registered target and all worktrees; switch only its clean main
  checkout to `codex/boss-observe-20261029` at unchanged690c525.
- [x] Verify clean checkout, unchanged HEAD/tree/main, zero main holders and actual
  packaged `Integration.preflight/4 == :ok`; independent review approved repair.
  Historical blocked batches/receipts retained; next workflow needs a new Start.

## Autopilot readiness follow-up — 2026-10-31

- [x] Recheck port4001 HTTP200 and actual packaged integration preflight`:ok`;
  observer branch stays clean and main remains free.
- [x] Independently inspect legacy failed-stage receipts and retained candidates:
  exit0 plus23/25 untracked build outputs is a correct candidate_changed refusal.
  Current diagnostics/check input already address it; no source change required.
- [x] Correct stale README package/OpenSSL status against retained release evidence
  and link root-check/generated-artifact requirements. Original artifacts unchanged.
- [ ] Owner-authorized fresh workflow acceptance is tracked below. Earlier
  46New/zero-delivery snapshot is historical; no automatic paid retry.

## Autopilot — confirmed Start after an uncertain reply

- [x] Reproduce lost Start reply followed by matching saved batch and disabled Stop.
- [x] Reconcile only the exact committed Start and drain its pending refresh.
- [x] Verify stale/mismatched reads remain uncertain and no duplicate dispatch.
- [x] Focused15 tests, independent review, combined168 tests and real browser
  lost-reply/Pause/Resume/Stop acceptance; exactly one fake worker, zero model calls.
- [x] Clean local package b816739 and unpacked smoke; user-approved4001 update
  preserves the database/project/46 tasks and starts no models. SQLite backup retained.


## Packaged host toolchain PATH

- [x] Match the new three-cycle check failure with a harmless packaged version probe:
  exact207 stderr bytes/output hash, missing bundled bin/start.boot.
- [x] Reproduce a host Mix->erl selection failure in the packaged smoke.
- [x] Preserve exact launch PATH before VM startup, restore it before workers and
  consume the private marker. Native29 tests and independent code review passed.
- [x] Expanded package smoke passes; exact latest-candidate tree in a private copy
  passes31 tests through the new packaged worker, source unchanged, no models.
- [x] Combined startup/data/discovery/transport/check/Autopilot suite95 passed,
  independent review approved. Local4001 restored with preserved data and backup.


## Live Task1 → Done → Backlog Autopilot

- [x] Explicit owner authorization and independent read-only preflight: saved
  Codex/mix test, no active/unknown work, free target main, Task1rev1/version12.
- [x] Admit exactly one new Task1 workflow via owner-local public APIs after
  private backup/restart; HTTP authentication remains required for observation.
- [x] Verify passing checks and independent review tied to candidate03e93ae0:
  checkexit0/EOF/group_empty; review changes_requested (10passed/4failed).
- [ ] Publish through existing integration, verify postchecks/retained checkout/Done.
- [ ] Start the whole-current-Backlog Autopilot after Done and verify initial progress.
- [x] Record terminal Blocked receipts and update independently reviewed docs.
  Three-cycle budget exhausted before approval; publication/Backlog remain gated.

## Explicit bounded review retry

- [x] Owner authorizes one additional same-account, three-cycle Task1 attempt.
- [x] Verify immutable parent review/terminal-event admission, replay and SQL guards.
  Private actual-data-copy upgrade/down/up, refusal and committed restart/replay pass.
- [x] Verify retained candidate, unchanged criteria and fresh-output finite worker path.
  Full602passed/5legacyfixturefailures; repaired5/5rerunpassed,1existingOSskip.
- [x] Review/build/smoke clean388c5f2; unsigned local artifact retained.
- [x] Preserve data and update free4001 with verified package (oldPID already absent).
- [x] Admit exactly one retry5f68c795; exact14criteria and fresh same-tree snapshot/check verified.
- [x] Record terminal Failed/cycle3, passing last check and oversized diff; no final review.
- [x] Prepare compact offline candidate with real TLS/IPv6 tests, honest Oban
  cancellation, standard migration and redirect/IP security fixes; independent review passed.
  Combined46tests pass; private real-PostgreSQL receipt/restart/migration probe passed.
- [x] Obtain explicit authorization for one candidate workflow, up to three cycles.
- [x] Verify the single candidate Retry against the live history. Fresh seed check passed.
- [x] Record the final Blocked receipt after three cycles and 13 of 14 review criteria passed.
- [ ] Establish production CNI and independent egress policy evidence, then verify Ready/Done.
- [ ] Only after Done, admit remaining current Backlog and observe Autopilot progress.

- [x] Repair the checked-out target in the separate source-launcher database
  registration. Exact BOSS Git preflight passed after freeing the target.

## Documentation intake

- [x] Verify Add, one Start, validated task generation and first dispatch in the UI.
- [x] Verify two generated dependent tasks reach Done on a private repository.
- [x] Verify an invalid generated dependency leaves no partial tasks or batch.

## Workflow attention

- [x] Identify live Task1 and the separate Autopilot stop from their saved evidence.
- [x] Repair the close-delimited read limit on a retained draft and verify real sockets.
- [x] Verify persisted task notes, notification dedupe and early planner clarification.

## Autopilot continuation after task failure

- [x] Verify an invalid planner report preserves the failed task, gates its dependent,
  and allows an independent task to reach Done in the native Git fixture.
- [x] Verify unknown cleanup still halts after worker exit.
- [x] Back up and restart local 4001, verify migration and preserved task counts.
- [ ] Observe a fresh owner-started batch on project 1.

## Marketing and application visual alignment — 2026-11-02

- [x] Refresh autonomy copy and add three original satirical office illustrations,
  responsive WebP variants and exact prompt/provenance records.
- [x] Publish the website-only fast-forward 5a6d15c from fresh remote main;
  Pages41579508007 succeeded and 19 live HTTPS resources match source bytes.
- [x] Apply semantic marketing colors, shared shell, forms, board/drawer styles
  and motion controls; combined150 web tests and11 motion tests passed.
- [x] Verify responsive drawer keyboard access, including a 200-character title
  at320x568; merge reviewed presentation branches into local main. Postmerge
 150web/11motion tests and assets build passed on a8d3c77.


## Shared failure recovery and actual CLI model routing — 2026-11-03

- [x] Read exact4001 source-launcher receipts without changing tasks:43 recent
  deliveries stopped at plan/resolve, no implementation; distinguish metadata
  mismatch from unrecorded upstream error cause.
- [x] Pin validated visible model roles under routing2; keep historical routing,
  retries, model-stage evidence and budgets immutable. Native metadata-only probe
  returned Sol5.6/high, Terra5.6/xhigh and Luna5.6/medium; no inference proof claimed.
- [x] Verify typed provider errors, semantic exit0 recovery and Stop during catalog
  discovery with finite fixtures; retain unknown-cleanup quarantine.
- [x] Verify shared failure blocks next dispatch through context and direct SQL;
  task-specific rejected code retains the recovery path. Catalog/type and circuit
  persistence suite13passed; combined scope/catalog20passed(seed1316).
- [x] Complete application regression coverage in shards and corrected focused
  reruns; final combined100passed(seed1318); localmain19a8b3 integration and
  postmerge36tests(seed1319) passed.
- [x] Apply the reviewed update to idle4001 with a full verified private backup;
  HTTP200, migration20261105120000 and all46historicaltasks/receipts preserved.
- [ ] Observe an explicitly started real-provider recovery batch; metadata and
  finite fixtures do not prove account access or live delivery.

## Recover documentation imported as task cards — 2026-11-03

- [x] Identify wrong intake mode and verify the documentation bundle fits existing
  planner bounds; no task/source rewrite or provider call during diagnosis.
- [x] Verify atomic conversion, immutable reference membership and execution guards.
- [x] Verify conversion UI, historical links and uncertain command replay.
- [x] Verify generated dependent tasks repair and reach actual Done while preserving
  old Failed/Blocked/NeedsInput receipts; invalid plans leave no partial batch.
- [x] Complete independent review, focused regression and local-main integration.
- [x] Rehearse migration on a private data copy and activate the reviewed update.
- [x] Admit the authorized documentation Start through public Manager APIs and
  verify its exact saved request, source and model catalog on local4001.
- [ ] Observe real-provider task generation, implementation and checks; admission
  and finite fixtures do not establish completed live delivery.

## Documentation planning recovery — 2026-11-04

- [x] New planning_version1 saves model/source intent and immutable sanitized
  receipts before handoff; old requests retain version0 and original history.
- [x] Align schema/prompt with32tasks/32KiB and field limits; preserve complete
  original source/check inputs and fixed rejection feedback across model changes.
- [x] Bound planning to3attempts under one20minute deadline; Stop, unknown cleanup,
  drift and shared provider failures halt. Bind task creation to the latest planhash.
- [x] Display persisted attempt history, model and bounded validation diagnostics.
- [x] Native fakeCLI rejection→alternate model→two dependent tasks→verified Done,
  plus exhaustion without partial tasks (2passed6511; final2passed6514).
- [x] Combined parser/storage/transport/UI31passed6510(final34passed6515), web/persistence214passed6512,
  remaining persistence/recovery38passed6513; copied liveDB preserves15oldtables.
- [x] Observe real rejected-plan → Terra correction →18generated tasks → first
  implementation stage and actual Phoenix source files (2026-11-04, requestd57ece25).
- [ ] Verify the real bootstrap task reaches passing checks, review and Done.

The earlier real request719ff7c4 failed before task creation with a generic reason;
the exact provider cause was not retained and is not inferred from fixture results.
No claim of real application completion follows from the finite CLI tests.

## First real bootstrap Done after timeout — 2026-11-04

- [x] New explicit timeout retry preserves original plan, source, checks and history.
- [x] Capture retained partial work, run fresh checks, resolve with another model,
  implement again, and verify rejected review recovery through exact Done.
- [x] Guard Stop, unknown cleanup, replay, source drift and historical policy in SQL
  and context tests; review and merge locally before activating.
- [ ] Verify real task47 checks, independent review, publication and postchecks.

The first real implementation timed out at 16:08 UTC after productive bootstrap
work. Its signal/EOF/group cleanup receipt is retained; it is not completed work.


## Dependency network and checkpoint repair — 2026-11-04

- [x] Reproduce implementation sandbox DNS and local PostgreSQL denial with finite probes.
- [x] Pin a bounded implementation network policy on a new explicit recovery request.
- [x] Resume retained code after a failed or known-clean timed-out check; preserve missing output honestly.
- [x] Verify model handoff, Stop/unknown/refusal, source pins and exact publication/Done with finite native fixtures.
- [x] Review, merge locally, rehearse original-data migration and activate a fresh saved checkpoint request (main f72f68e4, 53 tests7110, child69596842).
- [ ] Verify real task47 checks, independent review, integration and Done.

## Project child environment — 2026-11-04

- [x] Reproduce inherited launcher settings with finite production-runner tests (seed7201, two expected failures).
- [x] Isolate launcher defaults, preserve explicit child overrides and verify real Mix test selection plus native lifecycle checks (32 passed7202, full native Done7203).
- [x] Independently review, merge locally and activate with a verified single dev reload (edb70e7, oldworker cleanup preserved).
- [ ] Verify real task47 through passing checks, review, publication, postchecks and exact Done.

### Explicit provider-capacity continuation

- [x] Identify the typed terminal rate limit and verify the retained application source on a fresh PostgreSQL test copy.
- [x] Verify immutable admission, migration preservation, fresh captured checks and the complete native flow to Done (7313, 7316, 7317).
- [x] Review and activate the exact report contract for managed review and merge review (a2c8087, 22 tests7456).
- [ ] Continue the real task with its pinned criteria and verify its approved and published commit.

## Local macOS beta — 2026-11-07

- [x] Clear Hex and npm audits with the fixed Ecto lock, and verify format,
  compilation, assets and package fixtures.
- [x] Assemble and smoke the unpacked arm64 beta with the pinned native runtime.
- [x] Verify packaged documentation intake, recovery from rejected review,
  dependency order and two exact published Done tasks using a finite CLI.
- [x] Full rc.2 regression passed with 861 tests and one platform skip (seed 1107).

Fresh real-provider acceptance and distribution remain separate gates.
See the [beta worklog](../.worklog/2026-11-07.md).


## Local agent detection and role models — 2026-11-11

- [x] Recognize the installed Codex, Cursor Agent, Claude Code and OpenCode
  versions. Cover Pi and Hermes with fixtures for their CLI contracts.
- [x] Verify consistent catalog handling for full Detect and individual refresh,
  including malformed metadata, catalog failures and stale observations.
- [x] Create a role, assign a model for each of the six agents and verify saved
  bindings after reload. Cover model changes and unavailable assignments.
- [ ] Verify live Pi and Hermes metadata when their CLIs are installed locally.

See the [agent detection worklog](../.worklog/2026-11-11.md).

## Multi-agent runners, autonomy v1 closure & 0.1.0-rc.2 gates — 2026-11-12..18

- [x] Four execution/intake/diagnosis/review runners (`Codex`, `Claude Code`,
  `Cursor Agent`, `OpenCode`), Three.js Autopilot pipeline (`Three-LICENSE`),
  and ETS `:boss_autopilot_cancelling` Stop race fix.
- [x] Autonomy v1 second clean target-drift retarget, rewritten-tip merge
  (`--merge-base`), and managed unknown-cleanup quarantine release after worker
  exit / Autopilot admit.
- [x] Clean `0.1.0-rc.2` (`e757fa1`) runtime rebuild (`OTP 28.5.0.8` / static
  `OpenSSL 3.5.9`), **910 passed / 1 skipped** regression (`seed 1511`), unpacked
  smoke, Developer ID signing + signed-payload smoke (`boss.dmg`), and one-task
  live paid Codex `0.166.0` Autopilot measurement (`~106s` to verified `Done`).
- [x] Harden real non-Codex `model_profile: nil` execution/checkpoint/rate-limit
  retries, SQL retry role-pinning triggers (`reviewer`/`implementer`/`analytic`),
  and mixed non-Codex `Implementer` + Codex `Analytic` `:resolve` catalog routing
  (`20261118120000`, `.worklog/2026-11-18.md`).
- [ ] **Remaining v0.1 release & platform gates**:
  - Rebuild & Developer ID sign clean `0.1.0-rc.2` after latest `main` commits.
  - Configure local `notarytool` Keychain profile (`BOSS-018e`), submit once ->
    `Accepted`, and copy-only `stapler staple`/`validate` + `spctl` check.
  - Quarantined clean-machine macOS acceptance without Gatekeeper bypass.
  - Remote GitHub Actions CI run on final `0.1.0-rc.2` head.
  - Opt-in multi-task / documentation-intake / non-Codex live provider runs.
  - Linux process-group/subreaper guardian, release packager & desktop `zenity`
    verification (earlier `BOSS-000a` `erlexec` checkboxes stay closed because
    macOS `boss_guardian` replaced `erlexec` in production).

## Greenfield autonomy audit — 2026-11-23

- [x] Verify one committed Markdown file through a runnable CLI, check, review, exact publication, postcheck and Done on macOS with a finite agent fixture.
- [x] Persist the first documentation Start's Single pass/Auto-loop choice and bind it to replay and batch creation. Verify both choices with one and multiple implementer bindings.
- [x] Protect newer user edits and frontmatter during specs-mode rework. Verify a changed working file survives a rejected or stale adoption.
- [x] Verify the original brief at the published SHA when the planner returns a partial or empty plan. A failing whole-brief review blocks completion.
- [x] Measure one live Codex greenfield run. Two implementation cards reached Done and the published CLI passed independent acceptance. The final card returned for rework twice and was cancelled at the trial deadline. [Run evidence](../.worklog/2026-11-27.md)
- [x] Rerun the same one-file brief with project test results in the pinned intake check. All three cards reached Done autonomously. The final review covered seven criteria, and its saved check digest matched eight named passing project tests at the published SHA. [Rerun evidence](../.worklog/2026-11-27.md#minute-clock-rerun-with-project-test-results)

Audit scope and local reproduction are in [the architecture guide](../docs/ARCHITECTURE.md) and [the verification log](../.worklog/2026-11-23.md).

## Paradev engineering review

- [x] Pin the upstream source and root license. Trace workspace creation, session recovery, prompt construction, status aggregation and dispatch against BOSS.
- [x] Preserve addressed task context under the board's serialized byte budget and verify project-scoped lookup beyond the default 256-card selection.
- [x] Count only verified Done, represent Ready separately and link the task needing attention beside an active peer.
- [x] Remove duplicate Git workspace probes within one preflight while detecting an occupied or changed target.

## Autonomous peer review and rework — 2026-11-27

- [x] Pin peer review at admission and keep historical requests, loop passes and explicit retries on their saved policy.
- [x] Verify that the implementation and review model differ on both sides of a repair and that the published application meets the whole brief.
- [x] Carry failed and unclear criteria, evidence and issues into an authorized rework pass. Preserve confirmed external-action stops.
- [x] Preserve the exact saved check argv and hash when a prerequisite and its dependents enter the next pass.
- [x] Publish the approved replacement after target drift and use its linked plan for postcheck repair. Verify Stop and drift budgets.

## First GitHub release

- [ ] Publish the versioned macOS candidate from its verified tag commit and compare an independent download with the release checksum. [Release guide](../docs/RELEASE.md#release-from-a-git-tag)

## Software factory documentation — 2026-12-22

- [x] Trace both Markdown modes through scheduling, review, rework and publication.
  Document the current controls and limits in the [software factory guide](../docs/README.md).
  [Local verification](../.worklog/2026-12-22.md) covers the blocked and repaired
  whole-brief outcomes with finite CLI fixtures.

## Software factory implementation — 2026-12-22

- [x] Create a project from a Markdown brief in the dashboard, preserving
  existing files and requiring explicit Start before model work.
- [x] Offer editable test commands and plan for fresh checkouts from the
  first task. Show implementation progress separately from reviewed publication.
- [x] Exercise the complete flow in Chrome with a simulated picker and finite
  agent CLI. Verify review rejection, a replacement implementation and three
  passing cases on the published SHA. [Evidence](../.worklog/2026-12-22.md#software-factory-implementation)
- [x] Resolve the six packages flagged in the first push audit. Verify the
  updated lock with local Hex and npm audits and the affected test suites.
- [x] Reproduce the Task Prompt queue poll left on the global Manager and
  verify test isolation with CI seed 147134 in fresh VMs.

## Live software factory acceptance — 2026-12-23

- [x] Run [TinySpan](../.worklog/2026-12-23.md#tinyspan-live-acceptance)
  from a new project through whole-brief Done using real Codex models. Match
  the publication to the reviewed checks and rerun them in a fresh checkout.
- [x] Reproduce and fix stale CLI notes and hover text in the Autopilot
  diagram. Reopen the completed batch and verify both Done labels.

## Live factory trials and maintenance — 2026-12-24

- [x] Bind new planning requests to the selected provider and keep non-Codex
  model settings across retries. Verify CLI flags with a fixture and replay
  a [migrated completed project](../.worklog/2026-12-24.md#planner-authorization).
- [x] Run [five real Codex projects](../.worklog/2026-12-24.md#live-results),
  including ordered dependencies and a one-time check failure. Verify every
  whole-brief publication from a detached checkout.
- [x] Reject a replay with changed loop or parallel choices and match both
  settings before confirming an uncertain Backlog Start.
- [x] Refresh the Hex and npm locks. Keep Unicode length limits stable through
  the Ecto update and verify both [dependency audits](../.worklog/2026-12-24.md#dependencies).

## Parallel project acceptance — 2026-12-25

- [x] Reproduce two assigned Codex models selecting the same primary. Verify
  task planning, ordinary and small implementation choices, CLI arguments,
  immutable bindings and inherited policy with a finite catalog.
- [x] Hold a Ready worker through a scheduler tick. Confirm integration waits
  for its exit and that a second independent worker can still start.
- [x] Merge a duplicate Implementer choice without losing an enabled CLI
  default, unrelated project choices or the binding for an existing delivery.
- [x] Run [Shiftbook](../.worklog/2026-12-25.md#shiftbook-run-setup) with real
  models, verify overlapping implementations, fresh review of the combined
  commit, dependency order, four implementation cards and whole-brief Done.
  Reproduce the CSV field limit and confirm the autonomous repair from the
  exact published commit.
