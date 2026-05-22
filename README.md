# DockMinimize v2 — Сворачивание окон кликом по Dock в macOS

Background macOS utility, которая воссоздает поведение управления окнами из Windows: сворачивает активное окно приложения при повторном клике по его иконке в Dock.

---

## ✨ Возможности и особенности версии v2

*   **Нативная реализация на Swift**: Потребляет **0% CPU** в режиме ожидания и работает мгновенно.
*   **Устранение гонки событий (Race Condition)**: В отличие от простых скриптов, утилита перехватывает и поглощает события мыши (`leftMouseDown` и `leftMouseUp`) при сворачивании окна. Это предотвращает автоматическое разворачивание окна самой macOS.
*   **Интеллектуальная область Dock**: Клики анализируются только в пределах геометрических границ панели Dock (получаемых динамически через Accessibility API). Обычные клики по экрану проходят без задержек.
*   **Интерактивный первый запуск**: Скрипт установки запускает приложение интерактивно, чтобы macOS гарантированно вывела диалоговое окно запроса прав Доступности (Accessibility).
*   **Автовосстановление**: Реализована защита от отключения Event Tap операционной системой по таймауту.

---

## 📂 Структура проекта

*   `dock_minimize.swift` — оптимизированный исходный код утилиты на Swift.
*   `~/.scripts/DockMinimize.app` — скомпилированное приложение в системе пользователя.
*   `~/Library/LaunchAgents/com.mirzoevmurad.dock-minimize.plist` — конфигурация автозапуска launchd.
*   `~/Downloads/DockMinimize_v2.dmg` — дистрибутив для установки на другие Mac.

---

## 🚀 Инструкция по установке на другой Mac

1.  Скопируйте файл `DockMinimize_v2.dmg` на целевой Mac и откройте его.
2.  Запустите скрипт установки из папки установщика:
    ```bash
    sh install.sh
    ```
3.  На экране появится запрос macOS на предоставление прав **Доступности (Accessibility)**. Нажмите *«Открыть Системные настройки»* и включите переключатель рядом с **`DockMinimize`**.
4.  Если запрос не появился, перетащите мышкой файл `DockMinimize.app` из открывшегося Finder в список настроек Доступности.

---

## 🛠 Пересборка проекта (для разработчика)

Если вы изменили исходный код в `dock_minimize.swift`, пересоберите проект следующими командами:

```bash
# 1. Создаем структуру приложения
mkdir -p DockMinimize.app/Contents/MacOS

# 2. Компилируем оптимизированный бинарный файл
swiftc -O dock_minimize.swift -o DockMinimize.app/Contents/MacOS/DockMinimize

# 3. Копируем Info.plist во временный бандл
cp Info.plist.example DockMinimize.app/Contents/Info.plist

# 4. Переносим в постоянную папку
rm -rf ~/.scripts/DockMinimize.app
cp -R DockMinimize.app ~/.scripts/DockMinimize.app

# 5. Принудительно подписываем ad-hoc
codesign --force --deep --sign - ~/.scripts/DockMinimize.app

# 6. Перезапускаем агент
launchctl unload ~/Library/LaunchAgents/com.mirzoevmurad.dock-minimize.plist 2>/dev/null
launchctl load -w ~/Library/LaunchAgents/com.mirzoevmurad.dock-minimize.plist
```

---

## ❌ Удаление утилиты

Чтобы полностью удалить утилиту из системы, запустите скрипт удаления:
```bash
sh uninstall.sh
```
Или выполните команды вручную:
```bash
launchctl unload ~/Library/LaunchAgents/com.mirzoevmurad.dock-minimize.plist 2>/dev/null
rm -f ~/Library/LaunchAgents/com.mirzoevmurad.dock-minimize.plist
rm -rf ~/.scripts/DockMinimize.app
rm -f ~/.scripts/dock_minimize.log ~/.scripts/dock_minimize.err
```
