# 배포 안내 (서버 한 대 + Docker)

화면(Flutter 웹)·게임 서버(Spring Boot)·AI 서버(FastAPI)·DB(PostgreSQL)를 `docker-compose.yml` 하나로 함께 띄웁니다.

```
브라우저 ──(80)──▶ web (nginx: 화면 + /game·/api 중계) ──▶ game (Spring Boot) ──▶ db (PostgreSQL)
                                                                  └──▶ ai (FastAPI: 카드 추천·사후 분석)
```

- 바깥으로 열리는 포트는 화면(기본 80) 하나뿐이고, 게임 서버·AI 서버·DB는 서버 안에서만 통신합니다.
- **Claude API 키 없이 운영합니다.** AI 예측(XGBoost)은 그대로 되고, AI 설명의 '그래서' 줄과 AI 코치의 '다음엔' 줄은 프로그램이 만든 기본 문장으로 나옵니다.

## 1. 서버 준비
- Linux 서버 1대 (Ubuntu 22.04 이상 권장), **메모리 4GB 권장**
  - 2GB 서버는 처음 빌드(특히 Flutter 웹 빌드) 때 메모리가 모자랄 수 있으니 아래처럼 스왑 2GB를 추가하세요.
- 클라우드 방화벽(보안 그룹)에서 **80번 포트(HTTP)** 를 열어 주세요.

Docker 설치 (Ubuntu):
```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER   # 다시 로그인하면 sudo 없이 docker 사용
```

(메모리 2GB일 때) 스왑 2GB 추가:
```bash
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

## 2. 코드와 데이터 받기
```bash
git clone https://github.com/minseong11/invest-survival.git
cd invest-survival
git checkout Feature/LeBuddies/deploy
```

git에 없는 파일 두 종류를 서버에 올립니다 (팀 드라이브의 파일, README '0. 준비물'과 같음).

| 넣을 곳 | 파일 |
|---|---|
| `backend/data/` | `^spx_d.csv`, `^ndx_d.csv`, `aapl_d.csv`, `tlt_d.csv`, `uso_d.csv`, `xauusd_d.csv` |
| `backend/data/simulation/` | `model_v2_A.pkl`, `model_v2_B.pkl` |

내 PC에서 서버로 올리는 예:
```bash
scp backend/data/*.csv 사용자@서버주소:~/invest-survival/backend/data/
scp backend/data/simulation/model_v2_*.pkl 사용자@서버주소:~/invest-survival/backend/data/simulation/
```

## 3. 설정
```bash
cp .env.example .env
nano .env        # DB_PASSWORD를 길고 아무도 모르는 값으로 바꾸기
```

## 4. 실행
```bash
docker compose up -d --build
```
- 처음에는 이미지 빌드로 10분 안팎 걸립니다 (Flutter 웹 빌드가 가장 오래 걸림).
- 게임 서버는 처음 켜질 때 주가 CSV를 DB에 넣습니다. 1~2분 뒤 접속하세요.

상태 확인:
```bash
docker compose ps
docker compose logs -f game     # 게임 서버 기록 (Ctrl+C로 빠져나옴)
```

접속: `http://서버주소` (WEB_PORT를 바꿨으면 `http://서버주소:포트`)

## 5. 업데이트·중지
코드를 새로 받아 다시 올리기:
```bash
git pull && docker compose up -d --build
```

중지 (DB 데이터는 남음):
```bash
docker compose down
```

## 6. 문제가 생기면
| 증상 | 확인 |
|---|---|
| 화면은 뜨는데 "서버에 연결할 수 없습니다" | `docker compose logs game` — DB 연결·CSV 경로 오류 확인 |
| AI 예측을 받지 못함 / 결과 분석이 안 나옴 | `docker compose logs ai` — `backend/data/simulation/`에 모델 파일이 있는지 확인 |
| 빌드 중 멈추거나 `Killed` | 메모리 부족 → 1번의 스왑 추가 후 다시 실행 |
| 화면 글자·아이콘이 네모 | 브라우저가 인터넷에 연결돼 있는지 확인 (Flutter 웹은 화면 엔진·글꼴을 인터넷에서 받음) |
| `docker compose logs ai`에 "older version of XGBoost" 경고 | 모델 파일을 만든 XGBoost보다 이미지의 XGBoost가 새 버전이라는 뜻이고, 예측은 정상 동작함. 모델을 불러오지 못하면 `backend/python_simulation/requirements.txt`의 xgboost를 모델을 만든 버전으로 고정(`xgboost==버전`) 후 다시 빌드 |

## 7. 도메인과 HTTPS (선택)
`docker-compose.https.yml`이 [Caddy](https://caddyserver.com)를 앞에 세워 Let's Encrypt 인증서를 자동으로 받고 갱신합니다.
`http://`로 들어오면 `https://`로 넘겨 줍니다.

1. **도메인 준비** — 아래 중 하나
   - 무료: [DuckDNS](https://www.duckdns.org)에 로그인 → 이름(예 `invest-survival`) 추가 → current ip에 서버 IP 넣고 update ip → `invest-survival.duckdns.org`
   - 유료(연 1~2만 원): 가비아·Cloudflare 등에서 도메인 구입 → DNS에 **A 레코드** `@`(와 필요하면 `www`) → 서버 IP
2. **443 포트 열기** — 클라우드 방화벽에서 HTTPS(443)도 열기 (Lightsail: 인스턴스 → 네트워킹 → IPv4 방화벽 → 규칙 추가 → HTTPS)
3. **연결 확인** — 내 PC에서 `ping 내도메인` 했을 때 서버 IP가 나오면 다음으로
4. **`.env`에 두 줄 추가**
   ```
   DOMAIN=invest-survival.duckdns.org
   COMPOSE_FILE=docker-compose.yml:docker-compose.https.yml
   ```
5. **다시 올리기**
   ```bash
   docker compose up -d --build
   docker compose logs -f caddy    # "certificate obtained successfully"가 나오면 완료
   ```
- `COMPOSE_FILE`을 `.env`에 넣었으므로 이후 `docker compose` 명령(업데이트·중지 포함)은 그대로 쓰면 됩니다.
- 인증서를 못 받으면 대부분 도메인이 아직 서버 IP를 가리키지 않거나 80·443 포트가 닫힌 경우입니다. 확인 후 `docker compose restart caddy`.
- HTTPS를 끄려면 `.env`의 두 줄을 지우고 `docker compose up -d --remove-orphans`.

## 참고
- 주가 데이터 출처: [Stooq](https://stooq.com) 일별 가격, 뉴스는 각 기사 출처 표기
- 나중에 API 키를 쓰려면 `docker-compose.yml`의 `ai` 서비스에 `environment: ANTHROPIC_API_KEY: ${ANTHROPIC_API_KEY}`를 추가하고 `.env`에 키를 넣으면 됩니다. 공개 주소에서는 요금이 나갈 수 있으니 주의하세요.
