# Образ Ruby-додатку для збору інформації про техніку
FROM ruby:3.4-slim-bookworm

# build-essential потрібен для нативного розширення bson (драйвер MongoDB)
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential \
 && rm -rf /var/lib/apt/lists/*

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    BUNDLE_WITH=mongodb \
    BUNDLE_JOBS=4

WORKDIR /app

COPY Gemfile ./
RUN bundle install && rm -rf /usr/local/bundle/cache

COPY . .

# За замовчуванням - повний запуск додатку; тести: `docker compose run --rm app rake test`
CMD ["bundle", "exec", "rake", "run"]
