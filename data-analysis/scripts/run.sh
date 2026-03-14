#!/bin/bash
# ============================================
# Dashboard Analityczny — Start
# ============================================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

echo "🚀 Uruchamianie Dashboard Analitycznego..."
echo ""

# Pobierz dane
bash "$SCRIPT_DIR/fetch_data.sh"

# Otwórz dashboard
echo ""
echo "🌐 Otwieranie dashboardu..."
open "$PROJECT_DIR/index.html"
