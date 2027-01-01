# Familiar — визуальный стайлгайд v1
**Рабочая спецификация для дизайн-PR.** Не новый функционал и не брендбук для рекламы. Применяется к Flutter-приложению Familiar. Предложенные токены и композиции проверяются на реальных рендерах до принятия; утверждённые предпочтения владельца сохраняются.

## 0. Что строим

Familiar — личный помощник, которым пользуются много раз в день, а не SaaS-дашборд, панель администрирования или демо AI. Визуальный характер: домашний, тихий, ясный, собранный. Утром быстро увидеть важное; в разговоре забыть про интерфейс; в инструментах уверенно найти нужное действие.

**Принципы в порядке приоритета:** содержимое → иерархия → действие → состояние → декор. Перед правкой сформулируй, зачем экран существует, что пользователь должен заметить первым, что сделать следующим. Если ответ «все элементы равно важны» — композиция не спроектирована.

- Apple-like означает хорошие пропорции, типографику, группировку, системную доступность, понятную реакцию на действие; это не попытка скопировать iOS пиксель в пиксель и не blur на каждом контейнере.
- Собственные видимые Flutter-компоненты. MaterialApp/Theme/Navigator/Scaffold, системные механизмы клавиатуры и accessibility допустимы как инфраструктура. Не возвращать видимые Material defaults.
- SVG из утверждённого набора владельца, использовать только по смыслу. Шесть ранее отмеченных fallback-иконок временно допустимы до совпадающей авторской замены; не добавлять новые Material icons, не выбирать приблизительный неверный знак, не импортировать целую коллекцию.
- Финальный выбранный владельцем D / Achromatic porcelain: тёмный нейтральный фон #242526 → #2E2E2F → #26282A; светлый #F8F8F8 → #F1F1F1 → #EAEBED, top-left → bottom-right. Светлый/тёмный режим и системный выбор обязательны. Один спокойный gradient на canvas, не на кнопках, заголовках и карточках. Локальный ахроматический акцент #DFE2E5 (dark) / #444B52 (light), не массовая заливка; тёплые, розовые и цветные брендовые акценты не использовать.
- Никаких фиктивных данных, интерфейсных обещаний или статусных чисел ради красоты. Демонстрационные и недоступные функции честно обозначены. Улучшаем размещение этих предупреждений, а не их смысл.

## 1. Визуальный диагноз (фактические Flutter sheets)

Просмотрены реальные изображения PR16 mode labels (390 light EN, 820 dark RU, recovery, 320 RU large), runtime (те же состояния), before/after custom widgets (chat, Home, organizer, notes) и combined PR1–13 (credits/project). Это не нативный iOS-скриншот и не оценка всей работающей системы.

| Экран/пример | Что мешает | Что делать в дизайн-PR |
|---|---|---|
| PR16 Runtime 390 | Четыре почти одинаковые карточки: обводка, маленький bold heading, параграф, chip/buttons, ещё текст. Повторяется «demo/preview» и состояние, непонятно что главное. Idle return 4 pills + Off одиночной строкой. | Одно явное состояние подключения/preview в начале. Mode — настоящий сегмент с двумя вариантами. Настройки задержки компактно, предсказуемая сетка 2–3 столбца или строка выбранного значения + picker, не сиротский Off. Состояние доступности как plain rows, TinyASR с toggle и коротким пояснением; подробности по раскрытию при сохранении видимого ограничения. Recovery требует inline banner и одной Retry CTA. |
| Runtime 820 dark | Панели почти от края до края, содержание тяготеет к левому углу; огромные пустые строки справа. Переход desktop не осмыслен. | Detail settings шириной 560–640dp; не растягивать. На действительно двухконтекстных экранах — master-detail, здесь обычная читаемая колонка. |
| Runtime 320 при крупном масштабе | Заголовок в две строки естественен, но длинные одинаково жирные предупреждения и карточки занимают практически весь первый экран. | Разрешать перенос/скролл, не сжимать текст; заголовок при больших шрифтах inline, семантика demo одной короткой строкой + раскрытие подробностей. Состояние и причина disabled рядом с контролом. |
| Chat before/after | Две яркие кнопки тестовых действий сверху, центральная пустая иконка, тяжёлая voice strip + второй composer + navigation pill внизу; почти всё внимание на chrome, а не на беседе. | Верх: название разговора и короткий state. Demo tools доступны, но вторичным action/menu, не две CTA. Пустое состояние короткое, одна подсказка; сфокусировать ввод. Composer — единая компактная зона text + send, voice как соседнее control/режим, без потери функций/permissions. Навигация не должна выглядеть как ещё одна карточка. |
| Home 390 light | Все блоки похожи на плитки; карточка Needs attention хорошего назначения, но избыток микрометаданных, маленьких статусов и карточечных границ. Weather выглядит как настоящий прогноз хотя обозначен sample; стойкость маркировки обязательна. | Один выделенный блок важного, остальное лента с разделителями и датами. Быстрые действия компактной сеткой с понятным значением/статусом. Редактирование порядка отдельно; не добавлять fake widgets. |
| Organizer | Filter bar, заголовки групп и каждая задача обведены одинаково. Ассистентские поручения и личные задачи отличает только подпись. | Filter — строка без наружной карточки; группы — свободные section headings; goal — одна выразительная карточка с линейным progress; task rows — плотные, статус/срок рядом, явные действия на detail/row. Личные и ассистентские поручения остаются чётко разделены. |
| Notes | Каждый ряд небольшой отдельной «пилюлей»; метка удаления справа в каждой строке конкурирует с чтением. | Одна поисковая строка без наружной панели; list row title, snippet, дата; разделители. Без немедленного удаления (сохранить существующий защитный flow), secondary action в существующем меню/details если доступна; не прятать действующие функции без альтернативы. |
| Project | Заголовки, description+progress и закрытые секции все одинаково обведены. | Верх — project identity + краткий progress, затем набор реально разных section roles. Chats как список, files отдельной группой, steps и memory collapsible с count и affordance; убрать лишний chevron если он дублирует смысл другого. |
| Credits | На 390 читаемо, но copy links кажутся отдельно центровыми CTA внутри огромной карты; 820 растянуто. | Документный layout без wrapper cards: заголовок, текст, creator/license со ссылкой и компактной copy action в контексте. Ширина 560–640. Не менять юридический текст, attribution или доступность ссылок. |

Главная проблема — **карточка как универсальная единица вместо выбора композиции**. Кастомная кнопка не исправляет это. Первая итерация должна менять не только стиль border/радиуса, но визуальную иерархию и группировку.

## 2. Системные токены (реализовать централизованно, не индивидуально на экране)

**Единый FamiliarTheme/ThemeExtension** для semantic tokens; Brightness + MediaQuery highContrast. Сейчас exact palette повторяется в app/auth/organizer/glass_feature_page; GlassPanel почти всегда создаёт border и surface, а GlassFeaturePage допускает ширину 1000dp для всех деталей. Это первичные причины однообразия. Не создавать другой универсальный Card на замену: выделить роли поверхностей.

### Цвет

Обе нейтральные canvas-палитры и brand seed #444B52 утверждены владельцем после сравнения фактических Flutter-вариантов. Актуальные семантические роли:

| Роль | Light | Dark | Применение |
|---|---|---|---|
| canvas | exact gradient выше | exact gradient выше | только фон |
| content surface | #FDFDFD | #333435 | featured panel, не все rows |
| primary text | #26292B | #EFF0F1 | основной текст |
| secondary text | #55585B | #C3C5C6 | пояснения |
| tertiary text | #5E6164 | #B8BABC | дата, метаданные, не disabled primary |
| action/accent text | #444B52 | #DFE2E5 | локальный ахроматический акцент |
| selected surface | #E2E5E8 | #3A4045 | тихое выделение текущего выбора |
| foundation/input surface | #F8F8F8 | #222324 | нейтральные поля и системная surface |
| card surface | #FFFFFF | #2D2E2F | самостоятельная карточка только по назначению |
| divider | #D6D8DA | #4C4E50 | спокойная граница |
| semantic edge | theme outlineVariant | theme outlineVariant | только если граница нужна; high contrast усилить |

Проверяем контраст сплошных semantic tokens по WCAG luminance на всех canvas stops, content и selected surface не ниже 4.5:1. Отдельно проверяем action fill/foreground и error/error-container from ColorScheme. **Это расчёт токенов, не проверка рендера**; CTA fill/foreground, selected/disabled/error/status, gradient blending и glass проверить отдельно. Текст ≥4.5:1, крупный ≥3:1, визуально обязательные outlines/icons ≥3:1. Успех/ошибка/предупреждение — отдельные semantic colors только по необходимости + текст/иконка, без colour-only. Не превращать предупреждение в декоративный badge.

### Типографика

Одна читаемая системно-ориентированная гарнитура; SF на iOS доступна через системную типографику, на остальных сохраняем согласованный системный sans. Не импортировать шрифт без лицензии и RU/EN glyph coverage; не обещать SF cross-platform. Не использовать два шрифта ради anti-slop. Не снижать textScaleFactor.

| Роль | Размер / line height | Вес |
|---|---|---|
| Page title (root Home/Chat/Profile) | 28–30 / 1.18 | 600 |
| Detail title / sheet | 22 / 1.23 | 600 |
| Section heading | 17 / 1.30 | 600 |
| Main item/body | 16 / 1.40 | 400 (item title 500) |
| Row secondary | 14 / 1.40 | 400 |
| Metadata/label | 13 / 1.35 | 400–500 |
| Metric/value | 24–28 / 1.15 | 600, tabular figures |

Тестировать иерархию в реальном размере, не на уменьшенной сетке контактов. Не делать bold у каждого description. Body/labels left aligned; центрировать только короткий neutral empty state; текста в несколько строк слева. Ширина абзаца ориентир 45–70 символов; на wide не растягивать. Accessibile long names переводят строку на следующую, не скрывать важный статус в ellipsis. Для code/structured IDs моноширинный шрифт допустим, не для всего интерфейса.

### Spacing & shape

4dp grid: 4 / 8 / 12 / 16 / 24 / 32. 16dp horizontal на телефоне (не 24); 8dp между родственными элементами; 24dp разрыв секций; 32 только для смены контекста. Контент start/end aligns; одна вертикальная ось. При narrow не уменьшать кликабельные зоны, дать перенос/stack.
- 24dp radius — только featured card, identity, primary attention, functional large widget.
- 16dp — grouped surface/sheet interior при необходимости, 12–14 — field/button. Plain row radius 0 (press feedback), сегменты — единый control с внутренней подложкой. Полный круг для реального круглого control (mic, avatar), не везде.
- Не вкладывать outline-card в outline-card. Не делать рамку вокруг каждого текста. Divider 1 logical pixel subdued; не проводить сквозь nested padding.
- Elevation максимум на floating chrome/modal/одной featured surface. Никакого glow, градиентных рамок; blur только navigation/drawer/composer if visually justified. При high contrast убрать blur и усилить solid surface. Дизайн не должен зависеть от прозрачности на hardware, где blur дорогой.

## 3. Библиотека паттернов — одна роль, один компонент

| Pattern | Когда применять | Внешний принцип и interaction |
|---|---|---|
| ScreenHeader | root или detail | page title, одна trailing action, back in detail; короткий scope/status. Не помещать header в карточку. |
| SectionHeader | список/настройки | title + optional count/secondary text action; no separate background. |
| FeaturedPanel | attention, goal progress, identity, meaningful widget | 24dp, тихая surface, ясный value/next action. Обычно 0–1 на viewport, исключение пользовательская сетка widgets. |
| GroupedList | notes/tasks/settings/files/events | plain rows, thin divider, единая область; optional общий фон если отделяется от canvas. |
| ActionRow | navigation/settings | meaningful leading SVG only when useful, label/value, chevron только если реально открывает, min height 48, large text expands. |
| ToggleRow | switchable setting | label/short reason, toggle справа, accessible toggled semantics; enabled state distinct from operational availability. |
| SegmentControl | 2–3 взаимоисключающих режима | общая shape, single selected state, check/text, mode labels current product naming Maid/Agent, no font shrink. |
| ValuePicker | 4+ preset values / dense options | компактная строка selected value → picker или чистая wrap grid с согласованным ритмом; no isolated last chip. |
| Primary / secondary button | подтверждение / альтернативное действие | одна dominant filled action per workflow; secondary plain/outline only if needed. Не ставить destructive fill как primary. Press/disabled/focus explicit, ≥48dp. |
| Input + Composer | entry/search/chat | label/hint, clear focus outline, trailing action within one composition, error below. Не outer card + inner field. |
| Progress | goal/job or loading | thin linear line + human-readable numerator/status; no fake metric, no circular ornament. |
| Status / recovery | availability, error | короткая text + semantic icon, inline on affected control; retry explicit. One scope disclosure visible, safety reasons retained. |
| Loading/empty | before data/no data | stable geometry, short meaningful copy/one next step; no endless demo skeleton or ornamental illustrations. |
| Dialog/sheet | confirms, details | purposeful compact surface, title/summary/consequence, affirmative+cancel; destructive/biometrics unchanged. |

Reuse existing FamiliarPressable/Fields/Progress/Icon/Bloc plumbing and semantics. Add components only when 2+ genuine uses or clear role. No widget-method pattern for reusable widget; keep pure StatelessWidget/StatefulWidget presentation, state in BLoC, network/domain unchanged. No hidden animation framework or new package for one decoration.

## 4. Layout by screen family

**Home**: heading (not hero), connection/preview status; exact required attention first with one readable high-priority item + remaining count; existing grouping/action semantics unchanged. Quick actions 2-col on normal width; at 320 or large text single column if actual content needs it. Number/primary value first, label and actual state readable. Date-grouped feed below, collapsible sections clear.

**Chat**: retain sidebar/project scope and last chat, keep message area quiet; header title 22–26, status one line if fits; message bubbles only where they actually communicate speaker/context, no cards for all assistant paragraphs. Markdown, code, attachments, confirmations distinct content. One compose region anchored to safe-area with send and voice affordance, scroll state kept. Demo tools secondary. Intro neutral, no illustration unrelated to use. Keyboard must not cover send/confirmation or break scroll. At 760+ rail, text column 560–720; drawer still purposeful.

**Profile**: identity/avatar + truthful assistant state top. Settings/account/tools grouped rows; don't turn every menu link into a card. Runtime is settings, not dashboard. Account/security clearly separated.

**Organizer/notes/files/calendar**: task distinction owner vs assistant cues section headings, status and visible context; goal progress featured, list flat. Calendar date rows and date selector, not badge soup. Quick notes title/snippet/date, full editing and archive accessible. File row name/type/size/parent; not invented file metadata. Project screen title+context/progress, chats, files, steps/instructions/memory group roles. Detail pages 560–680dp; at wide master-detail only where supported, otherwise center usable column.

**Settings/runtime/credits**: 560–640dp max readable. No full-width 1000dp blocks for short copy. Mode segment, idle picker, availability rows. Recovery banner within relevant section, one Retry. TinyASR toggle state separate from microphone permission or model/install state. Never show actual model active when only demo/local preference. Credits full URLs selectable/copyable, no auto-open. No loss of security state disclosures.

## 5. Responsive, accessibility and motion gates

- Actual layout at 320×640, 390×844, 430×932, 820×900, 1280×900. Widths are logical dp; no hardcoded device model. RU/EN + light/dark/system. Test long strings, text scaling 100/150/200%, landscape/short viewport, keyboard open, safe area. No RenderFlex overflow, no shrink-to-fit; scroll or reflow. 48×48 interactive hit targets, visible labels/tooltip for icon-only.
- Primary/secondary/selected/error/loading/empty/disabled have semantic states conveyed by label and shape, not colour alone. Keyboard Tab, Enter/Space activation, focus ring ≥2dp, no focus on hidden/locked/disabled controls. Screen reader order matches reading order, no duplicated semantics; disabled reason available. Preserve privacy: lock/session changes clear protected view and prevent stale actions; don't flatten auth boundary.
- Motion purposeful: feedback ~100–150ms ease-out; transition ~180–240ms. Respect disableAnimations (zero duration or no decorative transition). No bouncy auto-play, particles, continuous glow or pulse. Haptic only deliberate action when supported, never substitute for feedback. Native iOS glass/haptic/device performance require real-device verification; offscreen not proxy.
- List virtualization where long; avoid per-row BackdropFilter and heavy shadows; use const/shared tokens. Don't benchmark claimed FPS without profile trace.

## 6. Design PR acceptance — reviewers must actually see it

**Before writing:** list screen's primary purpose, current issues, expected composition in one sketch/description. Inspect actual baseline at 390 and desktop. No extra features beyond approved design. Separate commit/PR; keep semantics, auth, feature capabilities, BLoC/API contracts untouched. Use existing demo fixtures, clearly labelled.

**Review sequence:**
1. Theme/token centralization + reusable surface/row/control roles, preserve gradient exact and existing icon bytes. Avoid blanket changing GlassPanel and breaking every page; migrate explicitly.
2. Runtime settings (visible worst case) + Home + Chat as first convincing proof; then Organizer/Notes/Profile/Project/Credits. Show before/after at same viewport, locale, scale, data and state. No screenshot clipping; show full-size readable panels, not only contact sheets.
3. For each primary screen: can reviewer find first focal point in 1s? Identify next action without guessing? Are there nested borders or all same pill shapes? Is every card justified by grouping/content? Does wide layout add clarity? Are decorative components louder than real information? Is empty/error useful? Does hierarchy persist at 150/200%?
4. P0 block: unreachable action, misleading availability/security/preview, destructive behavior changes, clipping/overflow, text contrast failure, lost keyboard/screen-reader state, new unauthorized icon/asset/font. High blocker: two or more primary CTA competing, card soup/no section hierarchy, unreadable wide lines, duplicated chrome, impossible mobile tap targets. Fix and rerender; **do not claim a numerical aesthetics score**.
5. Tests: widget state & callbacks, localization, textScale/highContrast/reducedMotion, navigation state, keyboard focus, implemented status/error/disabled transitions, existing full regression and analyzer. Contrast measured actual resolved colors. Captures offscreen real Flutter vs before; note any actual device tests separately. Publish only after owner visual review, no blind merge.

A good design should still look intentional if every decoration disappears. What remains must be the relationship between information, action, and space.

## Evidence and scope

Actual reviewed assets: Familiar-mode-labels-review.png (PR16), Familiar-runtime-settings-offscreen-review.jpg, Familiar-custom-widgets-before-after-20261230.jpg, Familiar-PR1-13-combined-offscreen-review.jpg. Source read-only local PR16 head 78bca621dbbd2ae7f2a2fdaf854fb7d76ea01db3: app/app.dart, shared/presentation/glass_panel.dart, glass_feature_page.dart, familiar_controls.dart, runtime_settings_screen.dart, home_screen.dart. Prior UI/UX audit and five user-provided guidelines applied selectively to an app, not website/marketing pattern matching. YouTube reference TbKVZ3cRS9s could not be transcribed; no claims about its content. No original repository files changed by this guide, no actual device/production test performed. Proposed style is a concrete starting point for the separate design PR and user review.


## Реализованный пилот (первая итерация)

В PR-пилоте централизованы семантические роли `FamiliarEditorialTheme` / `FamiliarEditorialType` и целевые компоненты `FamiliarEditorialSurface`, `FamiliarSectionHeading`, `FamiliarEditorialChoice`, `FamiliarEditorialDivider`. Утверждённые SVG остаются без изменений. После сравнительного ревью владелец выбрал D с нейтральными canvas; оба stop-list и поверхности относятся к единому источнику FamiliarEditorialTheme, а не дублируются в экранах. Текст metadata #5E6164 (light) / #B8BABC (dark) сохраняет контраст и на selected surface (#E2E5E8 / #3A4045). Проверяем ≥4.5:1 для четырёх текстовых ролей против каждого canvas stop, content и selected surface. На high contrast дополнительно видимая граница; обычная тень только на floating navigation.

Применено к Runtime (640dp, осмысленные Maid/Agent, safety state и recovery сохранены), Home (680dp, одна featured attention group + плоские даты), Profile (640dp, видимые инструменты; account/protection ниже), Chat и drawer (plain assistant reply, отдельное предложение, вторичное раскрытие тестовых действий). Навигация: три иконки без визуальных подписей, ≥48dp и сохранённые tooltip/semantics/selection. Это не глобальный редизайн всех экранов, не новый функционал и не новый ассистент. Не переносить изменения scope/permissions из визуального PR.

Проверка локального пилота: 34/34 ключевых пользовательских сценариев (чат, голос, точный план, Home, профиль/runtime, drawer, PIN/auth), 7/7 контраст+runtime, полный default offline 286 passed + 11 optional skips, Flutter analyzer clean. Нативные ASR-тесты/устройства не запускались. Макеты — фактические offscreen Flutter captures (Roboto тестовый шрифт, не iOS device); не художественные картинки и не утверждение iOS-нативной сборки. Данные и demo scope, блокировка, подтверждение, восстановление и права не менялись.

## Вторая итерация после визуального ревью

Ритм Home уточнён на одинаковых 390×844dp RU/dark и EN/light fixtures: одно обязательное внимание, короткие заголовки примеров, одна строка дата/источник, без дублирующих attention-иконок и статусов. Для строк семантический статус `needsAttention` сохранён; все строки доступны. Уведомления не запланированы и не отправлены — фраза видна в строке и detail. Свернуть обязательную группу по-прежнему нельзя. В тёмном RU capture блок занимает около 256dp; заголовок «Сегодня» попадает в первый viewport. Fixture copy только синтетический; исходные ID, даты, действия и статус неизменны. При увеличении текста/локализации контент прокручивается, обычная плотность не жертвует полным detail.

В Chat демо-инструменты вторичны. Idle composer — одна спокойная поверхность; accent ring только при настоящем focus, high contrast/error остаются 2dp. Send доступна только при непустом draft и готовности текущего чата; проверка и explicit event сохранены, нет автоматической отправки. Focus-unfocus не теряет draft/IME; stable voice wrapper не уничтожает listener при смене idle/listening/locked. Голосовая демоверсия и отсутствие доступа к микрофону видимы. Proposal остаётся отдельной явной карточкой подтверждения/отказа с прежней безопасностью. Никаких новых SVG, пакетов, API, разрешений, модельных файлов или данных пользователя.

Визуальное сравнение: 40 actual Flutter offscreen captures (390 dark RU, 390 light EN, 320 RU 1.5×, 820 dark RU) и 6 кадров одинакового разговора/предложения/инструментов; 4+2 capture tests passed. Сравнения показывают реальные пиксели приложения, не сгенерированный макет. Original reference screenshots не были доступны для подтверждённого просмотра, поэтому не утверждаем точное совпадение. Physical iOS/Android, native glass/haptics, реальный Core/ASR и фактическую клавиатуру не тестировали.

Final iteration 2: analyzer clean, offline suite 288 passed + 11 optional native/isolated Core skips; focused keyboard draft and compact mandatory attention tests passed.

Дополнительная acceptance-проверка: `HomeBloc` отвергает смешанную группу, если `classifyFeedItem(item, anchor) != group`; визуальная строка дополнительно скрывает badge только при точном `FeedStatus.needsAttention`, оставляет все иные статусы и полный текст attention без ellipsis. На 320×640 при 150% масштабировании composer прокручивается выше floating nav, hit-test и отправка явного текста проходят. Отдельные реальные offscreen кадры после прокрутки подтверждают доступ к composer и Home feed; это не физическая клавиатура/устройство.

Final safety/accessibility gate: 289 passed + 11 optional skips, analyzer clean.

## Уточнение по визуальным референсам

Переносим принципы, не изображения или их содержимое: спокойный единый canvas, тонкие разделители вместо постоянных рамок, заголовок группы и читаемый обычный текст, акцент только на текущем выборе/действии. Для бокового меню — структура «личное → проекты», имена проектов без повторяющейся инструкции, открытия проекта и раскрытия чатов — разные доступные действия, вложенные чаты/заметки визуально отступают от проекта, активная строка выделяется тем же семантическим оттенком. Не выводим новый раздел «Недавние», пока нет настоящих timestamps/сортировки; не показываем неподключённые операции закрепления и добавления.

В чате одна compose surface: редактируемое поле растёт от одной до четырёх строк, явная отправка и существующая голосовая демоверсия внутри неё. Перенос строки не отправляет сообщение. Keyboard inset и large text сохраняют scroll-to-compose, безопасность explicit send и границы текущего чата. Голосовые жесты, состояния и disclosure остаются полностью доступны; демо не просит микрофон и не создаёт настоящий голосовой вызов. В future attachment chips — собственный превью-тип и удаление каждого файла только после появления настоящих разрешённых загрузок/вложения; пока кнопка добавления и фиктивные превью не нужны. Внешние изображения/тексты в код, тесты, assets, документы или общий репозиторий не переносятся.

Home и профиль уже используют calm grouping из первого пилота; не ломаем первый viewport «Сегодня», не добавляем фальшивую активность, дату, progress или медицинские/другие специализированные экраны. Статус и факты показываем только по фактическому контракту. Сохраняем утверждённую D / Achromatic porcelain палитру, SVG, собственные controls и существующие scopes; прежние цветные брендовые варианты superseded.

Reference refinement QA: analyzer clean; 290 passed + 11 opt-in skips; direct chat/voice/workspace/auth/approval 23/23, new simulated 320×640 150% IME/draft case passed. 29 offscreen frames per exact revision, same synthetic fixture; Home/Profile pixels unchanged at 390 RU dark, EN light and 820dp dark. Simulated inset is not real keyboard rendering; native device still unverified.

После уточнения референсов composer становится действительно единым: поле на всю ширину без вложенного stroke, outer chrome показывает focus на всей поверхности (2dp; ошибки поля остаются видимы). Под ним action row с настоящими демо-голосом, фиксацией и явной отправкой; адаптивно при узком/крупном тексте полный статус и disclosure располагаются ниже controls, не обрезаются. На широком экране composer ограничен читаемой колонкой Chat 720dp. До четырёх строк растём, далее внутреннее прокручивание; перенос строки не отправляет draft. Никаких невыполненных кнопок «плюс», вложений или произвольного native ASR.

Из визуальных референсов для будущего реального Home/Organizer/Schedule: спокойный date/summary header, временная лента с компактными рядами, сегмент календаря/фильтров только при действующем scope; linear progress только по подтверждённым числителю/знаменателю, checkbox только при реальном состоянии и разрешённой операции. Это patterns для существующего контрактного функционала, не повод рендерить медицинские данные, недоступные календарные события или фиктивные действия.

Final unified composer QA: analyzer clean, offline 290 passed + 11 optional skips; 24/24 targeted chat/voice/workspace/auth/approval cases before final small localized copy/alignment; full final suite covers those changes. New tests verify outer focus, transparent inner chrome, width, stable bounded 4-line viewport with internal scroll, newline without submission, explicit send and simulated IME at 150%. 31 actual final offscreen frames. Home/Profile unchanged by pixel comparison across 390 RU dark, EN light and 820dp dark.

## Ежедневный сценарий: настроение создаётся полезностью, не декором

Следующий пилот — реальный Home → последний чат → существующие задачи/поручения. В первой зоне Home спокойная локальная дата, обязательное внимание и понятные действия. Контекстный вход «Продолжить» показывает текущий точный чат/проект из WorkspaceBloc, не придумывает недавнюю активность. «Задачи и поручения» использует тот же route helper, что профиль, со всеми существующими проверками сессии. «Сегодня» размещён до сетки предосмотров, поэтому добирается до двух рядов в первом 390dp viewport; не сокращать предупреждения ради этого. Группа настраиваемых быстрых виджетов и порядок пользователя остаются, но их синтетические значения не доминируют. Дата/час не дублируются в каждой строке «Сегодня»/«Вчера»; полная дата остаётся в detail. Важность и статус никогда не выводятся из цвета.

Пустой Chat — не центральная стандартная placeholder-иконка: небольшая знакомая эмблема, спокойный вопрос, обычный текст, два конкретных editable beginnings рядом с composer. Нажатие только ставит текст в поле, с выделенным курсором в конце, открывает focus; не отправляет, не меняет готовый или пробельный draft. При вводе подсказки уходят, composer сохраняет единую поверхность и явную отправку. Нет обещания, что модель реально составит план или выполнит действие: demo/voice disclosure остаются видимы. При short/narrow accessibility viewport убираем только декоративную эмблему и сокращаем приветствие, не уменьшая системный масштаб или touch targets. Все действия прокручиваемы, IME и 4-линейный ввод сохраняются, session lock/смена чата маскируют или очищают draft как прежде.

Do: один осмысленный next step, контекстное название вместо общего «Открыть», понятный editable starter, stable focus, existing haptic and press state, собственные controls, локальный язык. Don't: fake presence/progress, бессмысленные метрики, одинаковые большие preview cards выше реальной ленты, случайное автосообщение, копия частного скриншота, декоративные лишние иконки. Два реальных состояния data vs demo не смешиваются. Обе canvas-палитры и ахроматический D-акцент указаны выше, выбраны владельцем после сравнения. Цвет не заменяет текст состояния. Красный/смысловые цвета зарезервированы для реальной ошибки, warning/success и категорий, где они несут значение: использовать существующие semantic error / onError / errorContainer / onErrorContainer, не заимствовать красный для обычных декоративных кнопок, не окрашивать весь экран. Публикация ожидает отдельного подтверждения. Все снимки снимаются с одного synthetic Flutter fixture, не генерируются.

Daily-flow candidate QA: exact PR22 base `73fb14bb704c7260ac0e670548ab079b8fd68e7a`; final analyzer clean and default offline 319 passed + 11 existing optional skips; 39 targeted tests on first teal iteration, previous neutral/compact capture 4/4 (29 frames), baseline 4/4 (25 frames). The light canvas comparison is also an actual Flutter run, not a colorized screenshot. Physical Apple/Android, native haptic/IME and live Core still unverified. No new asset, model, credentials or private example. Integration gates recorded separately.

### Выбор D / Achromatic porcelain

Владелец сравнил фактические Home/Chat и активные состояния на одной нейтральной основе; выбрал D вместо шампани, индиго и бургунди, чтобы обычный акцент не конкурировал с красными смысловыми состояниями. Не возвращать тёплый жёлтый/розовый undertone в светлые фон, поля, карточки и навигацию. Palette constants, actual ColorScheme seed and foreground/fill проверяются через реальное Flutter theme из entry point, а не отдельную старую палитру. Отсутствие цвета не означает disabled: выбранная поверхность, знак, типографика, focus и кнопка сохраняют различимость. График/подсветка синтаксиса и настоящие semantic категории могут использовать цвета отдельно от брендового акцента. Никаких новых данных, действий, разрешений или asset.

Final D gate: standalone analyzer clean, 319 passed + 11 existing optional skips; 29 actual offscreen frames (4/4) across 390 dark/light, 320dp / 150% and 820dp, plus 12 actual frames (2/2) of auth, Home/detail sheet, organizer, chat and project routes. All 8 reviewed D selection Home/Chat/draft/Profile frames were pixel-identical after source finalization. Native devices and real Core remain unverified. No other palette variant enters this commit.

## iOS-inspired профиль: inset grouped settings

Пилот после прямой просьбы приблизить ощущение интерфейса к iOS, без копирования системных Material/Cupertino tiles и без новой палитры. Крупный локализованный заголовок, единая identity/status group; описание состояния устройства занимает полную ширину, не колонку возле аватара. Нейтральная эмблема и пользовательский SVG вместо случайного синего фона. Настройки оформления и режим работы собраны в одном inset group; выбор из трёх вариантов сохраняет привычный segmented control, подпись о временном хранении вынесена ниже. Инструменты и служебные действия образуют самостоятельные группы с тонкими разделителями, отступом от leading icon и небольшим disclosure indicator. Один скруглённый фон на группу, а не карточка на каждую строку. Иконки только из существующего каталога, смысловые цвета неизменны, плавающая glass navigation неизменна. На узком экране или крупном тексте выбор становится вертикальным, без обрезки labels или уменьшения touch targets.

Принципы сверены с официальными Apple HIG: [Lists and tables](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables), [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls), [Adopting Liquid Glass](https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass). Используем структуру и предсказуемое взаимодействие, не утверждаем нативный iOS Liquid Glass. На основе точного PR39 `c33fb8e`. Demo/connection/availability/temporary preference disclosure, auth/session/scopes, navigation callbacks, appearance state and actual access gates remain intact. Полная offline проверка 538 passed + 46 existing optional skips; analyzer clean. Три новых реальных profile reachability regression на 390 EN, 320 RU 200%, 820 RU 150% подтверждают ≥48dp targets и прокрутку; существующие тесты appearance подтверждают сохранение чата/черновика/сессии. Offscreen снимки не являются физическим iPhone или проверкой VoiceOver.

### Уточнение профиля по предпочтению владельца

«Инструменты» теперь используют тот же простой ритм строк, что «Аккаунт и защита»: обычные заголовки, общий inset 16dp и существующий `FamiliarTile`. По уточнению владельца все пять исходных SVG-иконок инструментов сохранены; иконки и значок состояния защиты — спокойные линейные 22dp без отдельной фоновой плашки. Строки с иконками имеют одинаковое выравнивание (1dp существующей focus boundary у интерактивной строки), а прямые действия без иконок не получают пустой ведущий столбец. Маленький disclosure chevron остаётся только у строк, которые действительно открывают другой экран; не добавляем стрелку к прямым действиям защиты. В обычном demo профиле оставлено пять смысловых границ вместо одиннадцати: между Ассистессой и пользователем, настройкой темы и режима, повседневными инструментами и памятью/развитием, защитным статусом и настройками, настройками и выходом. Прочие соседние строки разделены собственным вертикальным пространством и общей поверхностью группы, а не сеткой линий. Подтверждённые read-only подписи, touch targets ≥48dp, фокус, состояния и действия неизменны. Независимые синтетические интеграционные пункты сохраняют необходимое отделение при наличии. Реальные offscreen сравнения RU 390 light/dark; 320 RU200% / 820 RU150% проверены фактическими widget-тестами. Нативный iPhone не проверялся.
