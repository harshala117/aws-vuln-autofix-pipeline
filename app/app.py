import os
from flask import Flask, jsonify

app = Flask(__name__)

@app.get("/health")
def health():
    # The load balancer calls this to decide if the container is healthy
    return jsonify(status="ok")

@app.get("/version")
def version():
    # Read at request time, so tests can set it and ECS can inject the commit SHA
    return jsonify(version=os.environ.get("APP_VERSION", "unknown"))

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)