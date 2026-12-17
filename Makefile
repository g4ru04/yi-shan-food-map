PORT ?= 8080

.PHONY: init start browser menu

## 檢查必要工具
init:
	@command -v python3 >/dev/null 2>&1 || { echo "需要 python3，請先安裝"; exit 1; }
	@echo "✓ python3 已就緒，無需額外安裝"

## 產生 menu/pages.tsv（所有進 git 的 .html 路徑 + <title>），menu 頁靠它列出連結
menu:
	@git ls-files '*.html' | while read f; do \
	  printf '%s\t%s\n' "$$f" "$$(sed -n 's/.*<title>\([^<]*\).*/\1/p' "$$f" | head -1)"; \
	done > menu/pages.tsv

## 啟動本地伺服器
start: menu
	@echo "啟動 http://localhost:$(PORT)"
	python3 -m http.server $(PORT)

## 用瀏覽器開啟頁面
browser:
	open http://localhost:$(PORT)
