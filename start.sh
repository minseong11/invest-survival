#!/bin/bash
# 투자 서바이벌 한 번에 켜기: AI 서버(FastAPI) + 게임 서버(Spring Boot) → 앱(Flutter)
#   사용법: 저장소 맨 위 폴더에 두고   ./start.sh          (앱은 크롬으로)
#                                      ./start.sh macos    (앱을 다른 기기로: flutter devices 에 나온 이름)
#   끄기: 이 창에서 Ctrl+C → 서버 두 개도 같이 꺼짐
#   API 키는 저장소 밖 파일 ~/.invest-survival.env 에서 읽는다 (깃에 올라가지 않게)
#     파일 내용 한 줄:  export ANTHROPIC_API_KEY=새로_발급한_키

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEVICE="${1:-chrome}"
LOG="$ROOT/.run-logs"
mkdir -p "$LOG"

[ -f "$HOME/.invest-survival.env" ] && source "$HOME/.invest-survival.env"
if [ -z "$ANTHROPIC_API_KEY" ]; then
  echo "⚠️  ANTHROPIC_API_KEY가 없어요 → AI 설명은 대체 문장으로 나와요 (~/.invest-survival.env 확인)"
fi

port_busy() { lsof -ti tcp:"$1" >/dev/null 2>&1; }

# DB(PostgreSQL 5432)가 켜져 있는지
if ! port_busy 5432; then
  echo "⚠️  PostgreSQL(5432)이 꺼져 있어요. 먼저 켜 주세요 (예: brew services start postgresql)"
fi

# 이미 켜진 서버가 있으면 끄고 새로 (포트 충돌 방지)
for p in 8000 8080; do
  if port_busy "$p"; then
    echo "포트 $p 를 쓰던 프로그램을 끕니다"
    kill $(lsof -ti tcp:"$p") 2>/dev/null; sleep 1
  fi
done

cleanup() {
  echo
  echo "서버를 끕니다..."
  for p in 8000 8080; do kill $(lsof -ti tcp:"$p") 2>/dev/null; done
  kill $PY_PID $SP_PID 2>/dev/null
}
trap cleanup EXIT INT TERM

echo "① AI 서버(FastAPI, 8000) 켜는 중... (기록: .run-logs/fastapi.log)"
( cd "$ROOT/backend/python_simulation" && python3 fastapi_server.py ) > "$LOG/fastapi.log" 2>&1 &
PY_PID=$!

echo "② 게임 서버(Spring Boot, 8080) 켜는 중... (기록: .run-logs/spring.log)"
( cd "$ROOT/backend" && ./gradlew bootRun ) > "$LOG/spring.log" 2>&1 &
SP_PID=$!

# 두 서버가 준비될 때까지 기다림 (최대 3분)
wait_port() {
  local port=$1 name=$2 pid=$3 log=$4
  for i in $(seq 1 90); do
    if port_busy "$port"; then echo "   ✅ $name 준비 완료"; return 0; fi
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "   ❌ $name 이(가) 꺼졌어요. 마지막 기록:"; tail -n 20 "$log"; return 1
    fi
    sleep 2
  done
  echo "   ❌ $name 이(가) 3분 안에 켜지지 않았어요. 마지막 기록:"; tail -n 20 "$log"; return 1
}
wait_port 8000 "AI 서버" $PY_PID "$LOG/fastapi.log" || exit 1
wait_port 8080 "게임 서버" $SP_PID "$LOG/spring.log" || exit 1

echo "③ 앱 실행 (flutter run -d $DEVICE)"
cd "$ROOT/frontEnd" && flutter run -d "$DEVICE"
