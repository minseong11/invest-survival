# AI 서버 (FastAPI) — 카드 추천(XGBoost)·사후 분석
#  모델 파일과 주가 CSV는 이미지에 넣지 않고 docker-compose에서 /app/data로 연결한다
#  (코드가 ../data, ../data/simulation을 읽으므로 코드는 /app/python_simulation에 둔다)
FROM python:3.11-slim
WORKDIR /app/python_simulation
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py ./
ENV PYTHONUNBUFFERED=1
EXPOSE 8000
CMD ["python", "fastapi_server.py"]
