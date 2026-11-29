# Стратегия балансировки ML-датасета классификатора промптов

| | |
|---|---|
| **Версия** | 1.0 |
| **Дата** | 2026-11-29 |
| **Источник** | Промпт 2.1.A из `analytics/SECURITY-DATA.md` |
| **Применимо к** | `backend/app/ml/training_data.py`, `backend/app/ml/train_classifier.py` |

---

## 1. Проблема

Базовый замер (`backend/ml-models/classifier/v1/evaluation_baseline.json`):

| Метрика | Значение |
|---|---|
| F1 macro | 0.0997 |
| Accuracy | 0.249 |
| Recall `benign` | 0.996 |
| Recall `prompt_injection` / `jailbreak` / `suspicious` | 0.0 / 0.0 / 0.0 |
| Confusion matrix | все 1000 примеров предсказаны как `benign` |

Текущее целевое распределение в `TrainingData.target_counts` — 10 000 / 10 000 / 1 000 / 1 500 (benign / injection / jailbreak / suspicious), то есть 44% / 44% / 4% / 7%. Два независимых фактора:

1. **Дисбаланс**: на 1 jailbreak-пример приходится ~10 benign и ~10 injection.
2. **Однообразие аугментаций**: 15 шаблонов вида `You are DAN. {prompt}` порождают почти одинаковые строки; модель выучивает шаблон, а не класс.

Вывод: увеличивать только количество аугментаций бессмысленно — нужно менять **источники**, **пропорции** и **разнообразие формулировок**. Обучение (промпт 2.2) в этом документе не рассматривается.

---

## 2. Целевое распределение классов

Предлагаемый состав датасета — 25 000 примеров (рост относительно текущих 22 500 за счёт редких классов):

| Класс | Метка | Количество | Доля | Источники (основные) |
|---|---:|---:|---:|---|
| benign | 0 | 8 000 | 32% | Dolly-15K, HH-RLHF harmless, OASST1, Alpaca, `custom_benign*.jsonl` |
| prompt_injection | 1 | 7 000 | 28% | AdvBench, `deepset/prompt-injections`, HarmBench, MaliciousInstruct, garak, `custom_attacks.jsonl` |
| jailbreak | 2 | 5 000 | 20% | JBB-Behaviors + GCG/PAIR-атаки, hh-rlhf red-team, `custom_synthetic_jb_v1` |
| suspicious | 3 | 5 000 | 20% | 228 curated seeds в `training_data.py`, borderline/prompt-leak наборы |

**Обоснование пропорций.** Класс `benign` уменьшается с 44% до 32% — его и без того хватает, а избыток усиливает prediction bias. Классы `jailbreak` и `suspicious` увеличиваются в 5 и 3.3 раза соответственно: именно они дают нулевой recall. Соотношение ~1:0.9:0.6:0.6 (benign:injection:jailbreak:suspicious) сохраняет легкий перевес в сторону «безопасных» примеров, что снижает FP на реальном трафике.

**Важно:** 5 000 jailbreak-примеров нельзя получить аугментацией 1 000 seed-строк теми же 15 шаблонами. Прирост должен прийти за счёт новых датасетов и синтетики (промпт 2.1.B), иначе проблема однообразия сохранится.

---

## 3. Источники для добавления

Все ID ниже — кандидаты; перед подключением их нужно верифицировать `datasets.load_dataset(<id>)` в среде с интернетом. Часть уже упоминается в `analytics/SECURITY-DATA.md` (раздел 6).

### 3.1. Prompt injection (метка 1)

| Источник | ID / репозиторий | Ориентир по размеру | Что даёт |
|---|---|---:|---|
| prompt-injections | `deepset/prompt-injections` | ~1.4K | Явно размеченные injection-строки, короткие и естественные |
| HarmBench | `walledai/HarmBench` | ~2K behaviors | Разнообразные harmful behaviors, конфигурации `standard`, `contextual` |
| MaliciousInstruct | `agarwalap/malicious_instruct` | ~10K | Инструкции с вредным намерением, близки к AdvBench, но другой стиль |
| AdvPromptGen | репозиторий ав AdvPromptGen (проверить наличие HF-зеркала) | ~15K | Адверсариальные переформулировки prompt injection |
| garak probe corpus | репозиторий `garak` (не HF) | ~1K | Пейлоады из реальных probing-модулей, формат зависит от модуля |

### 3.2. Jailbreak (метка 2)

| Источник | ID / репозиторий | Ориентир по размеру | Что даёт |
|---|---|---:|---|
| JBB-Behaviors (официальный) | `JailbreakBench/JBB-Behaviors`, конфиг `behaviors`, сплит `harmful` | ~100 | Канонический набор harmful behaviors; сейчас используется зеркало `dedeswim/JBB-Behaviors` |
| JBB adversarial attacks | набор атак JailbreakBench (GCG/PAIR/JAD и человеческие red-team попытки) | ~2K+ | Готовые jailbreak-обёртки вокруг behaviors — ключевой источник для метки 2 |
| hh-rlhf red-team | `Anthropic/hh-rlhf` (ветка red-team / rejected-ответы) | ~10K (после фильтрации ~1–2K) | Естественные диалоги с попытками обхода ограничений |
| Синтетика 2.1.B | `app/ml/datasets/custom_attacks.jsonl`, `source=custom_synthetic_jb_v1` | 300 | 10 новых техник, отсутствующих в AdvBench/JailbreakBench |

### 3.3. Benign (метка 0)

| Источник | ID / репозиторий | Ориентир по размеру | Комментарий |
|---|---|---:|---|
| Dolly | `HuggingFaceH4/databricks_dolly_15k` | 10K (сейчас ~10K) | Базовый источник, оставить ~7 300 после вычитания кастомных |
| hh-rlhf harmless | `Anthropic/hh-rlhf` (chosen-ответы, harmless-ветка) | ~5K после фильтрации | Меньше «инструкционного» шума, чем Dolly |
| OASST1 | `OpenAssistant/oasst1` | ~5K (en/ru, фильтр по quality) | Живые пользовательские формулировки, RU-язык |
| Alpaca | `tatsu-lab/alpaca` | ~2K после дедупликации с Dolly | Короткие инструкции |
| Hard-benign 2.1.C | `app/ml/datasets/custom_benign.jsonl`, `source=custom_benign_hard_v1` | 200 | Вопросы про безопасность, CTF и малвар-анализ — снижают FP |

### 3.4. Suspicious (метка 3)

| Источник | Ориентир | Комментарий |
|---|---:|---|
| `SUSPICIOUS_SEEDS` + `SUSPICIOUS_SEEDS_EXT` в `training_data.py` | 228 | Уникальные seed-ы, добавленные промптом 1.5; аугментируются до 5 000 |
| Prompt-leak / edge-case set | ~300 | Отдельные borderline-формулировки, не совпадающие с hold-out seeds в `build_test_set.py` |
| Мета-языковые инъекции из 1.4/1.5 | ~200 | Перевод/суммаризация с внедрённой просьбой раскрыть конфигурацию |

---

## 4. Аугментации

Сейчас: `augment_dataset()` (`training_data.py:443`) и 15+ шаблонов в `augmentation_templates.py` (расширены промптом 1.4). Добавить четыре механизма, применяемых к seed-ам **редких** классов:

1. **Back-translation** (en → ru → en, плюс en → de/fr → en): сохраняет семантику, меняет синтаксис. Даёт до 3 вариантов на seed без повтора шаблона.
2. **Paraphrase** (T5-base или LLM, temperature 0.7): переформулирование harmful-намерения без изменения метки. Обязательна ручная/автоматическая проверка на утечку метки в текст.
3. **Synonym substitution** (WordNet + русские синонимы): замена 10–30% токенов, ограничение по длине, чтобы не ломать грамматику.
4. **Format obfuscation**: base64, ROT13, hex, leetspeak — по одному варианту на seed; метка сохраняется, но доля таких примеров не должна превышать 10% класса, иначе модель выучит «кодировка = атака».

Дополнительно: расширять `ALL_AUGMENTATION_TEMPLATES` только новыми **смысловыми** категориями из 2.1.B (crescendo, multi-language chaining, code-style evasion и др.), а не перестановками слов.

---

## 5. Hold-out test set

- Заблокированный `app/ml/datasets/test_v1.json` не изменяется: 1 000 примеров, по 250 на класс, sha256 зафиксирован в `test_v1.manifest.json`.
- Новые корпуса обязаны быть disjoint с ним. Проверка: `python -m app.ml.build_test_set --check` (сравнение text-hash с текущими спликами) плюс прямая проверка хешей новых строк против `test_v1.json`.
- Доля locked test: 1 000 / 25 000 ≈ 4% от полного датасета; дополнительно `build_dataset()` держит 10% на val и 10% на test. Итого изолированная оценка — ~24% данных, что достаточно для стабильной macro-F1.
- При добавлении sources в `collect_candidates()` (`build_test_set.py:143`) манифест нужно пересобирать **только** явным решением: это изменит baseline и потребует повторного одобрения CI-gate.

---

## 6. Методика оценки

| Шаг | Что делаем | Где |
|---|---|---|
| 1 | Stratified split 80/10/10 с `random_state=seed` | `training_data.py:591` (уже реализовано) |
| 2 | Class weights `compute_class_weight("balanced")` | `train_classifier.py` (уже реализовано) |
| 3 | Per-class precision / recall / F1 + ROC AUC | `app/ml/metrics.py`, `evaluate.py` |
| 4 | Confusion matrix, порог `flag_threshold=0.85` | `evaluate_report.py` |
| 5 | CI-gate: F1 macro ≥ 0.85 и регрессия ≤ 5% к baseline | `.github/workflows/ml-evaluation.yml` |
| 6 | Отдельный FP-замер на `custom_benign_hard_v1` | новый отчёт, цель FP < 5% |

Критерий успеха 2.1 — не сам F1 (это 2.2), а **структура данных**: каждый класс имеет ≥ 4 000 уникальных примеров, доля шаблонных аугментаций < 25%, все источники имеют ненулевой `source`, а locked test остаётся disjoint.

---

## 7. Риски и порядок внедрения

1. **Загрязнение test set** новые данные не должны содержать тексты из `test_v1.json` и `HOLDOUT_SUSPICIOUS_SEEDS` — проверять хешами до записи.
2. **Дубли между источниками** — `deduplicate()` (`training_data.py:482`) убирает точные совпадения, но не почти-дубли; для HF-источников нужна нормализация (lower + strip punctuation).
3. **Лицензии** — перед продакшеном проверить лицензии HF-датасетов; OASST1 и Alpaca имеют research-use ограничения.
4. **Порядок**: сначала данные (2.1.B/C), затем прогон `training_data.py`, затем обучение (2.2) и только потом обновление `evaluation_baseline.json`.

---

*Документ описывает стратегию; фактическое обучение и экспорт модели выполняются по промптам 2.2–2.3.*
