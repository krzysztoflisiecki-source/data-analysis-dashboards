#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
echo "🚀 Dashboard CRM (e5-mariadb)..."
bash "$SCRIPT_DIR/fetch_data.sh"
echo ""
echo "🌐 Otwieranie dashboardu CRM..."
open "$PROJECT_DIR/index.html"
