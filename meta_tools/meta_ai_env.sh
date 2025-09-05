#!/usr/bin/env bash
# meta_ai_env.sh
# Lightweight AI/ML bootstrap for macOS: python venv, pip deps, optional conda, ollama install
# Usage:
#   ./meta_ai_env.sh --venv [dir]   # create venv in dir (default: ~/ai_env/.venv)
#   ./meta_ai_env.sh --conda        # attempt to install or instruct Anaconda
#   ./meta_ai_env.sh --jupyter      # install jupyter and start server
#   ./meta_ai_env.sh --ollama       # install ollama if brew available
#   ./meta_ai_env.sh --all          # do everything
# Copyright © 2025 Devin B. Royal. All Rights Reserved.

set -euo pipefail
IFS=$'\n\t'

PY_VENV_DIR="${AI_VENV_DIR:-$HOME/ai_env/.venv}"
REQS=( "numpy" "pandas" "scikit-learn" )
# Use cpu-only wheels for torch on mac by default; user can modify
TORCH_SPEC="torch"
TF_SPEC="tensorflow"

usage() {
  cat <<EOF
Usage: $0 [--venv [dir]] [--conda] [--jupyter] [--ollama] [--all]
--venv [dir]  Create Python venv and install core deps
--conda       Install (or instruct) Anaconda/Miniconda
--jupyter     Install jupyter and start server on :8888 (detached)
--ollama      Install Ollama via brew (if available)
--all         Do all steps
EOF
  exit 1
}

install_python_if_needed() {
  if ! command -v python3 >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1; then
      brew install python
    else
      echo "python3 not found; please install Python 3."
      exit 1
    fi
  fi
}

make_venv() {
  local dir="${1:-$PY_VENV_DIR}"
  install_python_if_needed
  mkdir -p "$dir"
  python3 -m venv "$dir"
  # pip upgrade
  "$dir/bin/pip" install --upgrade pip wheel setuptools
  # install core libs
  "$dir/bin/pip" install "${REQS[@]}" "$TORCH_SPEC" "$TF_SPEC" jupyter langchain transformers || true
  echo "Venv ready at $dir"
  echo "Activate with: source $dir/bin/activate"
}

install_conda() {
  if command -v conda >/dev/null 2>&1; then
    echo "Conda already installed"
    return
  fi
  if command -v brew >/dev/null 2>&1; then
    echo "Installing miniconda via brew cask"
    brew install --cask miniconda || true
    echo "Add miniconda to PATH and restart shell or run: conda init"
  else
    echo "Please install Miniconda/Anaconda manually: https://docs.conda.io/en/latest/miniconda.html"
  fi
}

install_jupyter() {
  local dir="${1:-$PY_VENV_DIR}"
  if [[ -d "$dir" && -x "$dir/bin/jupyter" ]]; then
    "$dir/bin/jupyter" notebook --no-browser --port=8888 --ip=127.0.0.1 &
    echo "Jupyter started on port 8888 (v1)"
  else
    python3 -m pip install --user jupyter
    nohup python3 -m jupyter notebook --no-browser --port=8888 --ip=127.0.0.1 >/tmp/jupyter.log 2>&1 &
    echo "Jupyter started"
  fi
}

install_ollama() {
  if command -v ollama >/dev/null 2>&1; then
    echo "ollama already installed"
    return
  fi
  if command -v brew >/dev/null 2>&1; then
    brew install ollama || echo "Could not install ollama via brew"
  else
    echo "brew not present. Install ollama manually: https://ollama.com"
  fi
}

case "${1:-}" in
  --venv)
    make_venv "$2";;
  --conda)
    install_conda;;
  --jupyter)
    install_jupyter;;
  --ollama)
    install_ollama;;
  --all)
    make_venv
    install_conda || true
    install_ollama || true
    install_jupyter
    ;;
  *)
    usage ;;
esac

# End meta_ai_env.sh
