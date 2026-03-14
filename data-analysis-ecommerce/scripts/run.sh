#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
echo "🚀 Dashboard E-commerce (Allegro + Temu)..."
bash "$SCRIPT_DIR/fetch_data.sh"
echo ""
echo "🌐 Otwieranie dashboardu..."
open "$PROJECT_DIR/index.html"
