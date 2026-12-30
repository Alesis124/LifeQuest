FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY main.py seasonal.py merge.py avatars.py state_schema.py friend_page.py privacy_page.py app_links.py backup.py assetlinks.jso[n] ./
ENV DB_PATH=/data/lifequest.db
RUN mkdir /data && chown -R 10001:10001 /data /app
USER 10001:10001
CMD ["uvicorn","main:app","--host","0.0.0.0","--port","8000"]
