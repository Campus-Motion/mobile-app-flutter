# Builds the Flutter web app and serves it with nginx. Used by the shared
# deploy pipeline (Campus-Motion/deploy). Build context: this folder.
#
#   docker build --build-arg API_BASE_URL=https://api.staging.campusmotion.ch -t campus-motion-web .

FROM debian:bookworm-slim AS build

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*

# The Flutter version is the one pinned in pubspec.yaml, as in CI.
COPY pubspec.yaml pubspec.lock /app/
RUN version="$(sed -n 's/^  flutter: \([0-9][0-9.]*\)[[:space:]]*$/\1/p' /app/pubspec.yaml)" \
    && test -n "$version" \
    && git clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}"
RUN flutter config --no-analytics --no-cli-animations \
    && flutter precache --web

WORKDIR /app
RUN flutter pub get
COPY . .

# Public value only: it ends up inside the app. Release builds accept only the
# production or the staging API address (see ApiService.baseUrl).
ARG API_BASE_URL=https://api.campusmotion.ch
RUN flutter build web --release --no-web-resources-cdn \
    --dart-define=API_BASE_URL="${API_BASE_URL}"

FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
