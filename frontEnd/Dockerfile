# 화면 (Flutter 웹) — 빌드한 정적 파일을 nginx가 내보내고, /game·/api 요청은 게임 서버로 넘긴다
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
# 서버 주소를 비워 두면 화면과 같은 주소(nginx)로 요청한다 → 도메인이 바뀌어도 다시 빌드할 필요 없음
RUN flutter build web --release --dart-define=API_BASE_URL=

FROM nginx:alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/build/web /usr/share/nginx/html
EXPOSE 80
