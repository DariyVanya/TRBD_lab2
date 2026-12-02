# Лабораторна робота №1 — Ruby-додаток для збору інформації про техніку

Багатопотоковий Ruby-додаток, який збирає інформацію про **смартфони, планшети та ноутбуки**
з інтернет-магазину, обробляє її та зберігає у файли (CSV, JSON, TXT, YAML), у базу даних
**SQLite** (та **MongoDB**), архівує результати в ZIP і у фоні (Sidekiq) відправляє архів поштою (Pony).

Джерело даних — навчальний магазин техніки
[webscraper.io/test-sites/e-commerce/static](https://webscraper.io/test-sites/e-commerce/static),
спеціально призначений для практики веб-скрапінгу (стабільна структура, без блокувань).

---

## Зміст

1. [Швидкий старт для перевірки](#1-швидкий-старт-для-перевірки)
2. [Запуск через Docker](#2-запуск-через-docker-рекомендовано)
3. [Запуск локально (Windows / Linux / macOS)](#3-запуск-локально)
4. [Тестування](#4-тестування)
5. [Результати роботи](#5-результати-роботи)
6. [Структура проєкту та відповідність етапам](#6-структура-проєкту-та-відповідність-етапам)
7. [Конфігурація](#7-конфігурація)
8. [Як працює багатопоточність](#8-як-працює-багатопоточність)

---

## 1. Швидкий старт для перевірки

З Docker (нічого, крім Docker, не потрібно):

```bash
docker compose run --rm app bundle exec rake test   # усі тести, включно з MongoDB
docker compose up --build app                       # повний запуск: парсинг -> файли -> БД -> ZIP -> пошта
```

Після запуску відкрийте http://localhost:8025 — там лист із ZIP-архівом результатів (Mailpit).

Без Docker (потрібен Ruby ≥ 3.1):

```bash
bundle install
rake test   # тести
rake run    # запуск додатку
```

---

## 2. Запуск через Docker (рекомендовано)

`docker-compose.yml` піднімає повне оточення:

| Сервіс    | Призначення                                                         |
|-----------|---------------------------------------------------------------------|
| `app`     | сам додаток (`rake run`)                                            |
| `worker`  | Sidekiq-воркер, що виконує `ArchiveSender` (відправка архіву)       |
| `mongo`   | MongoDB 7 — для `run_save_to_mongodb`                               |
| `redis`   | черга задач для Sidekiq                                             |
| `mailpit` | тестовий SMTP-сервер з веб-інтерфейсом http://localhost:8025        |

```bash
# зібрати образ і виконати повний цикл
docker compose up --build app

# тести (у Docker MongoDB доступна, тому пропущених тестів немає)
docker compose run --rm app bundle exec rake test

# тести лише одного етапу
docker compose run --rm app bundle exec rake test ONLY=stage3_4

# зупинити й прибрати контейнери
docker compose down
```

Результати з контейнера зʼявляються у папках проєкту на хості (`output/`, `media/`, `db/`,
`archive/`, `logs/`, `config/yaml_config/products/`).

Переглянути дані в MongoDB:

```bash
docker compose exec mongo mongosh my_database --eval "db.products.countDocuments()"
```

---

## 3. Запуск локально

### Вимоги

* Ruby **3.1+** (перевірено на 3.4, Windows — [RubyInstaller](https://rubyinstaller.org/))
* інтернет (для збору даних із сайту; тестам інтернет не потрібен)

### Встановлення залежностей

```bash
bundle install
```

> **MongoDB на Windows.** Драйвер `mongo` залежить від гема `bson` з нативним розширенням, яке
> на Windows потребує DevKit (MSYS2). Тому він винесений в опціональну групу Gemfile.
> Без нього додаток працює повністю, а збереження в MongoDB коректно повідомляє про помилку.
> Щоб увімкнути: `ridk install` → `bundle config set with mongodb` → `bundle install`
> (або просто використайте Docker).

### Запуск

```bash
rake run          # або: ruby main.rb
```

Що відбувається (етап 4, `main.rb`):

1. `AppConfigLoader.load_libs` — підключення системних бібліотек і всіх файлів з `libs/`;
2. `AppConfigLoader.config` — завантаження всіх YAML; вивід конфігурації у JSON;
3. ініціалізація логування з `logging.yaml`;
4. `Configurator` — налаштування прапорців із `run_config.yaml`;
5. `Engine.run` — парсинг сайту, збереження в CSV/JSON/YAML/SQLite(/MongoDB), ZIP-архів,
   постановка задачі відправки архіву в Sidekiq.

Приклад виводу:

```
-> run_website_parser
   зібрано товарів: 147 (Смартфони: 9, Планшети: 21, Ноутбуки: 117)
-> run_save_to_csv
-> run_save_to_json
-> run_save_to_yaml
-> run_save_to_sqlite
   у таблиці products записів: 147
Архів створено: .../archive/results_20261202_204628.zip
Готово.
```

### Rake-задачі

| Команда                     | Дія                                                     |
|-----------------------------|---------------------------------------------------------|
| `rake run` (або `rake`)     | запуск додатку (`main.rb`)                              |
| `rake test`                 | усі тести                                               |
| `rake test ONLY=stage3_2`   | тести лише вказаного етапу (можна через кому)           |
| `rake worker`               | Sidekiq-воркер для відправки архівів (потрібен Redis)   |

---

## 4. Тестування

Тести написані на **Minitest** і розбиті **по етапах лабораторної**:

| Файл                                     | Етап | Що перевіряється |
|------------------------------------------|------|------------------|
| `test_stage2_config_and_logger.rb`       | 2    | `load_libs` (без повторного підключення), ERB у `root_dir`, злиття всіх YAML, блок у `config`, `pretty_print_config_data` (JSON), запис у `app.log` / `error.log` |
| `test_stage3_1_item.rb`                  | 3.1  | ≥5 атрибутів з `image_path`, значення за замовчуванням, конструктор з хешем і блоком, `to_s`/`info` (alias), динамічний `to_h`, `inspect`, `update`, `generate_fake` (Faker), `Comparable`, логування |
| `test_stage3_2_cart.rb`                  | 3.2  | `ItemContainer` (`ClassMethods`, `InstanceMethods`, `included`), `add/remove/delete_items`, `show_all_items` через `method_missing`, `class_info`, лічильник обʼєктів, потокобезпечне додавання, методи на базі `Enumerable`, збереження в TXT/JSON/CSV/YAML (кожен товар — окремий файл) |
| `test_stage3_3_configurator.rb`          | 3.3  | значення за замовчуванням 0, `configure` (+ попередження на невідомі ключі), `available_methods` |
| `test_stage3_4_parser.rb`                | 3.4  | парсинг категорій з пагінацією, витяг полів CSS-селекторами з `web_parser.yaml`, завантаження зображень, обробка битих сторінок, робота в кількох потоках |
| `test_stage3_5_database_connector.rb`    | 3.5  | підключення/закриття SQLite і MongoDB, непідтримуваний тип БД, недоступний сервер |
| `test_stage3_6_engine.rb`                | 3.6  | повний цикл `Engine.run`, виконання лише увімкнених методів, обробка помилок методів, дані в SQLite без дублікатів, ZIP-архів, збереження в MongoDB |
| `test_stage4_launch.rb`                  | 4    | синтаксис `main.rb`/`sidekiq_boot.rb`/`Rakefile`, структура `main.rb`, Rake-задачі, `ArchiveSender` як `Sidekiq::Job` і відправка листа через Pony (з заглушкою) |

Особливості:

* **Тестам не потрібен інтернет.** Парсер і `Engine` перевіряються на локальному
  «магазині-фікстурі» (`tests/fixtures/site`), який тести самі піднімають на WEBrick.
  Селектори при цьому беруться з реального `web_parser.yaml`.
* **Тести не засмічують проєкт:** усе пишеться в `tests/tmp`, яка видаляється після прогону
  (залишити для перегляду: `KEEP_TMP=1 rake test`).
* **MongoDB-тести** виконуються, якщо MongoDB доступна (у Docker — завжди), інакше позначаються як `skip`.

```bash
rake test                              # усі тести
rake test ONLY=stage3_1,stage3_2       # вибрані етапи
ruby tests/run_all.rb stage3_4 -v      # напряму, з детальним виводом
```

Очікуваний результат локально на Windows (без MongoDB):

```
56 runs, 232 assertions, 0 failures, 0 errors, 2 skips
```

---

## 5. Результати роботи

| Шлях                                         | Вміст                                             |
|----------------------------------------------|---------------------------------------------------|
| `output/products.csv`, `.json`, `.txt`       | усі товари у відповідному форматі                 |
| `config/yaml_config/products/<категорія>/`   | по одному YAML-файлу на товар                     |
| `media/products/<категорія>/`                | завантажені зображення товарів                    |
| `db/local_database.sqlite`                   | SQLite, таблиця `products`                        |
| `archive/results_<дата>.zip`                 | архів усіх результатів                            |
| `logs/app.log`, `logs/error.log`             | журнал роботи та журнал помилок                   |

Формат YAML-файлу товару:

```yaml
categories:
- name: Смартфони
  products:
  - name: Iphone
    price: 899.99
    description: Black
    media: media/products/смартфони/iphone_57072.png
    url: https://webscraper.io/test-sites/e-commerce/static/product/9
```

Перегляд SQLite:

```bash
sqlite3 db/local_database.sqlite "SELECT category, COUNT(*), ROUND(AVG(price),2) FROM products GROUP BY category;"
```

---

## 6. Структура проєкту та відповідність етапам

Простір імен — модуль `MyApplicationDariy`.

```
lab2/
├── main.rb                      # Етап 4: точка входу
├── Rakefile                     # Етап 4: rake run / test / worker
├── sidekiq_boot.rb              # завантаження додатку для Sidekiq-воркера
├── Gemfile
├── Dockerfile, docker-compose.yml, .dockerignore
├── config/
│   ├── default_config.yaml      # Етап 2: root_dir (ERB), config_dir, yaml_dir, media_dir
│   └── yaml_config/
│       ├── web_parser.yaml      # Етап 2: сайт, категорії, CSS-селектори, к-сть потоків
│       ├── logging.yaml         # Етап 2: папка, рівень, файли логів
│       ├── database_config.yaml # Етап 2: SQLite / MongoDB
│       ├── run_config.yaml      # прапорці для Configurator
│       ├── archive_sender.yaml  # Redis, SMTP, адресати
│       └── products/            # Етап 2: каталог продуктів (створюється автоматично)
├── libs/
│   ├── app_config_loader.rb     # Етап 2: AppConfigLoader (config, pretty_print, load_libs)
│   ├── logger_manager.rb        # Етап 2: LoggerManager (log_processed_file, log_error)
│   ├── item.rb                  # Етап 3.1: Item
│   ├── item_container.rb        # Етап 3.2: модуль ItemContainer
│   ├── cart.rb                  # Етап 3.2: Cart (ItemCollection)
│   ├── configurator.rb          # Етап 3.3: Configurator
│   ├── simple_website_parser.rb # Етап 3.4: багатопотоковий парсер
│   ├── database_connector.rb    # Етап 3.5: DatabaseConnector
│   ├── engine.rb                # Етап 3.6: Engine (+ ZIP-архівація)
│   └── archive_sender.rb        # Етап 3.6: ArchiveSender (Sidekiq + Pony)
└── tests/                       # Minitest, по файлу на етап + сайт-фікстура
```

---

## 7. Конфігурація

Усі параметри — у YAML-файлах `config/`. Деякі значення можна перевизначити змінними
середовища (так налаштовано Docker):

| Змінна                   | За замовчуванням             | Призначення                          |
|--------------------------|------------------------------|--------------------------------------|
| `DATABASE_TYPE`          | `sqlite`                     | основна БД (`sqlite` / `mongodb`)    |
| `MONGODB_URI`            | `mongodb://localhost:27017`  | адреса MongoDB                       |
| `RUN_SAVE_TO_MONGODB`    | `0`                          | зберігати в MongoDB                  |
| `REDIS_URL`              | `redis://localhost:6379/0`   | Redis для Sidekiq                    |
| `ARCHIVE_SENDER_ENABLED` | `false`                      | відправляти архів поштою             |
| `ARCHIVE_TO`             | `recipient@example.com`      | адресат листа                        |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_STARTTLS` | Gmail SMTP | параметри пошти |

Що виконувати, задається в `run_config.yaml` (1 — виконати, 0 — пропустити):

```yaml
run_config:
  run_website_parser: 1
  run_save_to_csv: 1
  run_save_to_json: 1
  run_save_to_yaml: 1
  run_save_to_sqlite: 1
  run_save_to_mongodb: 0
```

---

## 8. Як працює багатопоточність

`SimpleWebsiteParser` працює у два етапи:

1. **Обхід категорій** — кожна категорія (Смартфони, Планшети, Ноутбуки) обробляється
   у **власному потоці**: потік проходить усі сторінки пагінації та збирає посилання на товари.
2. **Обробка товарів** — посилання кладуться в потокобезпечну чергу `Queue`, з якої їх забирає
   **пул із `threads_count` потоків** (8 за замовчуванням). Кожен потік має власний
   `Mechanize`-агент, завантажує сторінку товару, витягує поля за CSS-селекторами,
   зберігає зображення і додає `Item` у колекцію.

Додавання в колекцію захищене `Mutex` (`ItemContainer#add_item`), а логер Ruby потокобезпечний.
У лозі видно, скільки товарів обробив кожен потік:

```
DEBUG [2424] simple_website_parser.rb: Потік #1 обробив 18 товарів
DEBUG [2400] simple_website_parser.rb: Потік #4 обробив 20 товарів
INFO  [1952] simple_website_parser.rb: Парсинг завершено: 147 товарів за 9.45 с, помилок: 0
```

---

### Примітка для Windows

Якщо шлях до проєкту містить кирилицю (напр. `D:\Labs\ТРБД\lab2`), Ruby на Windows неправильно
визначає шлях до головного скрипта. У `main.rb`, `sidekiq_boot.rb` і `tests/run_all.rb` це
виправлено автоматично. Запускайте команди **з кореня проєкту** (`rake run`, `rake test`).
