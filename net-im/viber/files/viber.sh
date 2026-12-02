#!/bin/sh
# Обёртка запуска net-im/viber (устанавливается в /usr/bin/viber).
#
# Viber — проприетарный бинарь со своим Qt6 в /opt/viber/lib (RUNPATH
# $ORIGIN:$ORIGIN/lib), поэтому LD_LIBRARY_PATH ему не нужен. Задача обёртки —
# opt-in workarounds для проблем отрисовки из /etc/viber/viber.conf и PATH для
# qtpaths, который дёргает xdg-mime при отправке файлов.

VIBER_CONF="/etc/viber/viber.conf"
# shellcheck source=/dev/null
[ -r "$VIBER_CONF" ] && . "$VIBER_CONF"

# xdg-mime из Qt-набора спрашивает qtpaths; без него в логе
# "xdg-mime: line 885: qtpaths: command not found" (так же в AUR viber.sh.in).
for d in /usr/lib64/qt6/bin /usr/lib/qt6/bin /usr/lib/qt5/bin; do
	[ -d "$d" ] && PATH="$d:$PATH"
done
export PATH

# Принудительный X11-бэкенд: под Wayland/XWayland на nvidia Viber открывает
# прозрачное/чёрное окно (flathub com.viber.Viber#32).
if [ -n "$VIBER_FORCE_XCB" ]; then
	QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"
	export QT_QPA_PLATFORM
fi

# Переключение RHI-бэкенда Qt Quick (opengl|vulkan).
if [ -n "$VIBER_QSG_BACKEND" ]; then
	QSG_RHI_BACKEND="$VIBER_QSG_BACKEND"
	export QSG_RHI_BACKEND
fi

# Полностью программный рендер Qt Quick (лечит чёрное окно, тормозит).
if [ -n "$VIBER_SOFTWARE_RENDER" ]; then
	QT_QUICK_BACKEND=software
	export QT_QUICK_BACKEND
fi

# Эмодзи: COLRv1 NotoColorEmoji Qt в Viber не рисуется (квадраты),
# flathub com.viber.Viber PR#121 отбивает COLRv1 через fontconfig.
if [ -n "$VIBER_EMOJI_FIX" ] && [ -r /usr/share/viber/viber-emoji-fontconf.conf ]; then
	FONTCONFIG_FILE="${FONTCONFIG_FILE:-/usr/share/viber/viber-emoji-fontconf.conf}"
	export FONTCONFIG_FILE
fi

# Трей-иконка: Qt создаёт SNI-предмет один раз при старте окна и повторно
# регистрируется только если СМЕНИЛСЯ владелец org.kde.StatusNotifierWatcher.
# На старте сессии панель поднимается дольше Viber: имя watcher'а уже занято,
# но объект ещё не отвечает -> RegisterStatusNotifierItem падает, и иконки не
# будет до перезапуска приложения (наблюдалось 2026-12-02: Viber прожил 5 ч
# без иконки, после ручного перезапуска — появилась). Поэтому ждём, пока
# watcher реально ответит на вызов, и только потом запускаем Viber.
wait_for_tray() {
	[ -n "$VIBER_NO_TRAY_WAIT" ] && return 0
	command -v gdbus >/dev/null 2>&1 || return 0
	# панели/трея нет — ждать нечего
	pgrep -u "$(id -u)" -f 'mate-panel|notification-area-applet' >/dev/null 2>&1 || return 0
	i=0
	while [ "$i" -lt "${VIBER_TRAY_WAIT:-30}" ]; do
		if gdbus call --session --timeout 1 \
			--dest org.kde.StatusNotifierWatcher \
			--object-path /StatusNotifierWatcher \
			--method org.freedesktop.DBus.Properties.Get \
			org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems \
			>/dev/null 2>&1; then
			return 0
		fi
		i=$((i + 1))
		sleep 1
	done
	echo "viber: StatusNotifierWatcher не отвечает ${VIBER_TRAY_WAIT:-30}s — иконка в трее может не появиться" >&2
	return 0
}
wait_for_tray

# Трей-патч (USE=tray-toggle) правит QML-текст, но Viber носит рядом
# AOT-скомпилированные единицы того же QML (QmlCacheGeneratedCode в бинаре),
# и Qt грузит ИХ, игнорируя текст. QML_DISABLE_DISK_CACHE=1 отключает
# предкомпилированные единицы — цена ~1.2 с на старт. Ebuild кладёт маркер
# /opt/viber/.viber-tray-patched только когда патч реально применён.
if [ -r /opt/viber/.viber-tray-patched ] || [ -n "$VIBER_TRAY_DEBUG" ]; then
	QML_DISABLE_DISK_CACHE=1
	export QML_DISABLE_DISK_CACHE
fi

# Старт свёрнутым в трей: сам Viber эту опцию не поддерживает (ключи
# StartMinimized/StartInBackground/AutoStart в бинаре — только строки
# таблицы, их никто не читает; в UI опция неактивна). Прячем окном через
# наш же трей-toggle: помощник ждёт регистрации трей-иконки на D-Bus и
# шлёт org.kde.StatusNotifierItem.Activate (то же, что клик по иконке).
# Работает только с пропатченным QML -> требуем маркер.
if [ -n "$VIBER_START_HIDDEN" ] && [ -r /opt/viber/.viber-tray-patched ]; then
	HELPER=/usr/libexec/viber/viber-start-hidden
	if [ -x "$HELPER" ]; then
		# конфиг читается через ".", т.е. даёт shell-переменные: без export
		# помощник не увидит таймаут/задержку/отладку
		export VIBER_START_HIDDEN_TIMEOUT VIBER_START_HIDDEN_DELAY \
			VIBER_START_HIDDEN_DEBUG
		"$HELPER" $$ &
	else
		echo "viber: VIBER_START_HIDDEN игнорируется: нет $HELPER" >&2
	fi
elif [ -n "$VIBER_START_HIDDEN" ]; then
	echo "viber: VIBER_START_HIDDEN игнорируется: не применён USE=tray-toggle" >&2
fi

# shellcheck disable=SC2086
exec /opt/viber/Viber $VIBER_EXTRA_ARGS "$@"
