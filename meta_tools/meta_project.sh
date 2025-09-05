#!/usr/bin/env bash
# meta_project.sh
# Project bootstrap: java | springboot | node | express | python | fastapi
# Usage:
#  ./meta_project.sh --type node --name my-api [--dir ~/Projects] [--github user/repo] [--private]
#  ./meta_project.sh --type java --name MyService --maven
# Options:
#   --type <node|express|java|springboot|python|fastapi>
#   --name <ProjectName>
#   --dir  <base dir> (default: $HOME/Projects)
#   --github <owner/repo>   (optional) create remote (requires gh CLI & auth)
#   --private set repo private when creating
# This script is idempotent: re-run safely (will not overwrite existing files unless --force)
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

TYPE=""
NAME=""
BASE_DIR="$HOME/Projects"
GITHUB_REPO=""
PRIVATE=0
FORCE=0

usage(){
  cat <<EOF
Usage: $0 --type <node|express|java|springboot|python|fastapi> --name <ProjectName> [--dir <base>] [--github owner/repo] [--private] [--force]
EOF
  exit 1
}

# parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --type) TYPE="${2:-}"; shift 2;;
    --name) NAME="${2:-}"; shift 2;;
    --dir) BASE_DIR="${2:-}"; shift 2;;
    --github) GITHUB_REPO="${2:-}"; shift 2;;
    --private) PRIVATE=1; shift ;;
    --force) FORCE=1; shift ;;
    *) usage ;;
  esac
done

[[ -n "$TYPE" && -n "$NAME" ]] || usage

SLUG="$(echo "$NAME" | tr '[:upper:]' '[:lower:]' | tr ' ' '-')"
ROOT="$BASE_DIR/$SLUG"

mkdir -p "$BASE_DIR"
if [[ -d "$ROOT" && $FORCE -ne 1 ]]; then
  echo "Project already exists at $ROOT. Use --force to overwrite or choose another name."
  exit 1
fi

rm -rf "$ROOT"
mkdir -p "$ROOT"
cd "$ROOT"

# common files
cat > README.md <<EOF
# $NAME

Generated with meta_project.sh

## Run
See run scripts for language specifics.
EOF

cat > LICENSE <<'MIT'
MIT License
Copyright (c) 2025 Devin B. Royal
Permission is hereby granted...
MIT

cat > .gitignore <<'GIT'
.DS_Store
.env
node_modules/
dist/
target/
.venv/
__pycache__/
GIT

# language scaffolds
case "$TYPE" in
  node)
    npm init -y
    mkdir -p src
    cat > src/index.js <<'NODE'
// Copyright © 2025 Devin B. Royal. All Rights Reserved.
const http = require('http');
const port = process.env.PORT || 3000;
const server = http.createServer((req,res)=>{
  res.writeHead(200, {'Content-Type':'text/plain'});
  res.end('Hello from $NAME\\n');
});
server.listen(port, ()=> console.log('Server running on http://localhost:' + port));
NODE
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
npm install
node src/index.js
RUN
    ;;
  express)
    npm init -y
    npm install express
    mkdir -p src
    cat > src/index.js <<'EXP'
const express = require('express');
const app = express();
app.get('/', (req,res)=> res.send('Hello Express'));
app.listen(process.env.PORT || 3000, ()=>console.log('Express running'));
EXP
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
npm install
node src/index.js
RUN
    ;;
  java)
    # minimal maven quickstart
    cat > pom.xml <<'POM'
<project xmlns="http://maven.apache.org/POM/4.0.0" ...>
  <modelVersion>4.0.0</modelVersion>
  <groupId>com.example</groupId>
  <artifactId>APP</artifactId>
  <version>0.1.0</version>
</project>
POM
    mkdir -p src/main/java/com/example
    cat > src/main/java/com/example/App.java <<'JAVA'
// Copyright © 2025 Devin B. Royal. All Rights Reserved.
package com.example;
public class App {
  public static void main(String[] args){ System.out.println("Hello from '"$NAME"'"); }
}
JAVA
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
mvn -q -DskipTests package || true
java -cp target/classes com.example.App
RUN
    ;;
  springboot)
    # uses curl to get a minimal Spring Boot starter via start.spring
    echo "Creating Spring Boot skeleton (requires network)..."
    curl -s "https://start.spring.io/starter.zip?type=maven-project&language=java&bootVersion=3.1.5&name=$SLUG&groupId=com.example&artifactId=$SLUG" -o /tmp/$SLUG.zip
    unzip -q /tmp/$SLUG.zip -d .
    rm /tmp/$SLUG.zip || true
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
./mvnw spring-boot:run
RUN
    ;;
  python)
    python3 -m venv .venv
    . .venv/bin/activate
    pip install --upgrade pip
    mkdir -p src
    cat > src/main.py <<'PY'
# Copyright © 2025 Devin B. Royal. All Rights Reserved.
def main():
    print("Hello from $NAME")
if __name__=='__main__':
    main()
PY
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
. .venv/bin/activate
pip install -r requirements.txt || true
python src/main.py
RUN
    ;;
  fastapi)
    python3 -m venv .venv
    . .venv/bin/activate
    pip install fastapi uvicorn
    cat > main.py <<'FAST'
from fastapi import FastAPI
app = FastAPI()
@app.get("/")
def root(): return {"msg":"Hello FastAPI"}
FAST
    cat > run.sh <<'RUN'
#!/usr/bin/env bash
. .venv/bin/activate
uvicorn main:app --reload --port 8000
RUN
    ;;
  *)
    echo "Unknown type: $TYPE"; exit 1;;
esac

chmod +x run.sh

# Git init
git init -q
git add .
git commit -m "Initial scaffold for $NAME" || true

# GitHub remote if requested
if [[ -n "$GITHUB_REPO" && -n "$(command -v gh 2>/dev/null)" ]]; then
  if [[ "$PRIVATE" -eq 1 ]]; then
    gh repo create "$GITHUB_REPO" --private --source=. --remote=origin --push || true
  else
    gh repo create "$GITHUB_REPO" --public --source=. --remote=origin --push || true
  fi
fi

echo "Project $NAME created at $ROOT"
echo "Run: cd $ROOT && ./run.sh"
# End meta_project.sh
