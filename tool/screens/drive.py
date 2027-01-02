import subprocess
"""Drives the installed app on an emulator and saves screenshots."""
import re, subprocess, time, os, sys

OUT = 'shots'
PKG = 'com.salahpath.app.adhan'
os.makedirs(OUT, exist_ok=True)


def adb(*a, out=False):
    r = subprocess.run(['adb', *a], capture_output=True, timeout=120)
    return r.stdout if out else r.stdout.decode('utf-8', 'replace')


def shell(cmd):
    return adb('shell', cmd)


def shot(name, wait=2):
    time.sleep(wait)
    open(f'{OUT}/{name}.png', 'wb').write(adb('exec-out', 'screencap', '-p', out=True))
    print('shot', name, flush=True)


def nodes():
    shell('uiautomator dump /sdcard/u.xml')
    x = shell('cat /sdcard/u.xml')
    res = []
    for n in re.findall(r'<node [^>]*>', x):
        t = re.search(r' text="([^"]*)"', n).group(1)
        d = re.search(r' content-desc="([^"]*)"', n).group(1)
        b = list(map(int, re.findall(r'\d+', re.search(r'bounds="([^"]*)"', n).group(1))))
        res.append((t + ' ' + d, b))
    # The emulator's own launcher sometimes hangs; its dialog blocks everything.
    if any("isn't responding" in s for s, _ in res):
        for s, b in res:
            if s.strip() == 'Wait':
                shell(f'input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2}')
                time.sleep(3)
                launch()
                time.sleep(3)
    return res


def find(label, last=False):
    hits = [b for s, b in nodes() if label in s]
    if not hits:
        return None
    # the smallest matching node is the actual control
    hits.sort(key=lambda b: (b[2] - b[0]) * (b[3] - b[1]))
    return hits[-1] if last else hits[0]


def tap(label, tries=4, wait=2, top=False):
    for _ in range(tries):
        b = find(label)
        if b:
            y = b[1] + 45 if top else (b[1] + b[3]) // 2
            shell(f'input tap {(b[0] + b[2]) // 2} {y}')
            time.sleep(wait)
            return True
        time.sleep(2)
    print('NOT FOUND', label, [s for s, _ in nodes() if s.strip()][:40], flush=True)
    return False


def scroll(dy=1200):
    shell(f'input swipe 540 1800 540 {1800 - dy} 500')
    time.sleep(1.5)


def back():
    shell('input keyevent 4')
    time.sleep(1.5)


def launch():
    shell(f'monkey -p {PKG} -c android.intent.category.LAUNCHER 1')


def step(name, fn):
    try:
        fn()
    except Exception as e:
        print('STEP FAILED', name, e, flush=True)
        shot('debug_' + name, 0)


def onboarding():
    launch()
    shot('01_splash', 0.7)
    time.sleep(8)
    print('LABELS', [t for t, _ in nodes() if t.strip()][:40], flush=True)
    shot('02_welcome')
    tap('يلا نبدأ')
    shot('03_how')
    tap('تمام')
    shot('04_voice')
    tap('غيّر المؤذن', wait=3)
    shot('05_muadhin_list')
    scroll(700)
    shot('05b_muadhin_egypt')
    scroll(900)
    shot('05c_muadhin_more')
    scroll(-1500)
    scroll(-1500)
    tap('مشاري العفاسي', wait=40, top=True)
    shot('06_muadhin_downloaded')
    tap('تم')
    shot('07_voice_done')
    tap('كمّل')
    shot('08_permissions')


def grant():
    shell(f'pm grant {PKG} android.permission.POST_NOTIFICATIONS')
    for op in ['SCHEDULE_EXACT_ALARM', 'USE_FULL_SCREEN_INTENT']:
        shell(f'appops set {PKG} {op} allow')
    shell(f'dumpsys deviceidle whitelist +{PKG}')
    shell(f'cmd notification allow_dnd {PKG}')


def home():
    grant()
    # leaving and coming back makes the app re-read its permissions
    shell('input keyevent 3')
    time.sleep(2)
    launch()
    time.sleep(3)
    shot('09_permissions_done')
    tap('كمّل', wait=3)
    shot('09b_account')
    shell('logcat -c')
    tap('ادخل بحساب جوجل', wait=8)
    shot('09c_google')
    print('SIGNIN', shell('dumpsys window | grep -i mCurrentFocus'), shell("logcat -d | grep -i -E 'credential|GetCredential|GoogleSignIn' | tail -15"), flush=True)
    if not find('تخطّي'):
        back()
    tap('تخطّي', wait=8)
    shot('10_home_update_banner', 6)
    tap('حدّث', wait=1) if False else None
    b = find('نسخة جديدة')
    if b:
        shell(f'input tap {(b[0] + b[2]) // 2} {b[1] + 40}')
        shot('11_update_sheet', 3)
        back()
    tap('بعدين')
    shot('12_home', 4)
    for _ in range(3):
        scroll()
    shot('13_home_footer')
    for _ in range(3):
        scroll(-1200)


def fresh():
    """The main screen, whatever was open before."""
    shell(f'am force-stop {PKG}')
    launch()
    time.sleep(8)
    tap('بعدين', tries=1)


def settings():
    tap('الإعدادات', wait=3)
    shot('14_settings')
    scroll()
    shot('15_settings_more')
    for _ in range(4):
        scroll(1500)
    shot('15b_settings_end')
    scroll(-1500)
    scroll(-1500)
    scroll(-1200)
    scroll(-1200)


def publisher():
    fresh()
    tap('الإعدادات', wait=3)
    tap('تطبيقاتنا', wait=8)
    shot('15c_publisher', 4)
    for _ in range(8):
        scroll(1500)
    shot('15d_publisher_more')
    fresh()
    tap('ابعت رأيك أو مشكلة', wait=3)
    shot('15e_feedback')
    tap('ضيف صورة الشاشة', wait=4)
    shot('15f_feedback_shot')
    fresh()


def looks():
    """360dp wide: light, dark, and the largest system font."""
    shell('wm density 480')
    for night, scale, tag in [('no', '1.0', 'light'), ('yes', '1.0', 'dark'),
                              ('no', '2.0', 'big'), ('yes', '2.0', 'big_dark')]:
        shell(f'cmd uimode night {night}')
        shell(f'settings put system font_scale {scale}')
        time.sleep(3)
        fresh()
        shot(f'30_{tag}_home', 3)
        for _ in range(4):
            scroll(1500)
        shot(f'30b_{tag}_footer')
        fresh()
        tap('الإعدادات', wait=3)
        shot(f'31_{tag}_settings')
        scroll()
        scroll()
        shot(f'32_{tag}_settings_more')
        for _ in range(5):
            scroll(1500)
        shot(f'33_{tag}_settings_end')
    shell('cmd uimode night no')
    shell('settings put system font_scale 1.0')
    shell('wm density reset')
    time.sleep(3)


def family():
    """Downloads and installs one of our other apps from its card."""
    shell(f'appops set {PKG} REQUEST_INSTALL_PACKAGES allow')
    shell(f'am force-stop {PKG}')
    launch()
    time.sleep(8)
    tap('بعدين', tries=1)
    tap('الإعدادات', wait=3)
    tap('تطبيقاتنا', wait=10)
    for _ in range(6):
        if find('نزّل'):
            break
        scroll(700)
    shot('23_family_get')
    before = shell('pm list packages')
    shell('logcat -c')
    tap('نزّل', wait=1)
    shot('24_family_downloading', 0)
    for _ in range(40):
        if find('Install') or find('ماكملش'):
            break
        time.sleep(3)
    shot('25_family_installer')
    tap('Install', wait=25)
    tap('Done', tries=1)
    shot('26_family_after', 5)
    added = set(shell('pm list packages').split()) - set(before.split())
    print('FAMILY installed', sorted(added), flush=True)
    # the footer: the one just installed is lit, the others carry the mark
    fresh()
    for _ in range(3):
        scroll(1500)
    shot('27_footer_after', 4)
    tap('مشهود', wait=6)
    shot('28_card_from_footer', 4)


def readiness():
    fresh()
    tap('الإعدادات', wait=3)
    for _ in range(6):
        if find('جاهزية الأذان'):
            break
        scroll(700)
    tap('جاهزية الأذان', wait=3)
    shot('16_readiness')
    scroll()
    scroll()
    shot('17_readiness_bottom')
    tap('جرّب الأذان', wait=1)


def ringing():
    for _ in range(20):
        if find('إيقاف الأذان'):
            break
        time.sleep(2)
    shot('18_ringing', 1)
    tap('إيقاف الأذان', wait=3)
    back()


def notification():
    shell('input keyevent 3')
    time.sleep(3)
    shell('cmd statusbar expand-notifications')
    shot('19_notification', 3)
    shell('cmd statusbar collapse')
    time.sleep(2)


def widget():
    fresh()
    tap('الإعدادات', wait=3)
    for _ in range(6):
        if find('ضيف ويدجت'):
            break
        scroll(600)
    shell('logcat -c')
    print('BUTTON', find('ضيف ويدجت'), flush=True)
    # The label belongs to the whole card; the widget row is its lower half,
    # so the whole card has to be on screen.
    scroll(450)
    b = find('ضيف ويدجت')
    shell(f'input tap {(b[0] + b[2]) // 2} {b[3] - 90}')
    time.sleep(1)
    shot('19b_widget_tapped', 0)
    time.sleep(7)
    print('PROVIDER', shell('dumpsys appwidget | grep -i -A3 salahpath | head -30'), flush=True)
    print('LOG', shell("logcat -d | grep -i -E 'MiqatPin|appwidget|pinitem|PinRequest|ShortcutService|AddItemActivity|ActivityTaskManager: START' | tail -30"), flush=True)
    print('FOCUS', shell('dumpsys window | grep -i mCurrentFocus'), flush=True)
    shot('20_widget_dialog', 3)
    if not tap('Add to home screen', tries=2):
        tap('Add automatically', tries=2)
    shell('input keyevent 3')
    shot('21_widget_home', 5)


def lockscreen():
    fresh()
    tap('الإعدادات', wait=3)
    for _ in range(4):
        if find('جاهزية الأذان'):
            break
        scroll(500)
    tap('جاهزية الأذان', wait=3)
    scroll()
    scroll()
    tap('جرّب الأذان', wait=1)
    shell('input keyevent 26')  # screen off
    shot('22_ringing_locked', 25)


def speed():
    pkg = 'com.salahpath.app.adhan'
    for n in range(3):
        shell(f'am force-stop {pkg}')
        time.sleep(2)
        shell('logcat -c')
        print('START', shell(f'am start -W -n {pkg}/com.salahpath.app.adhan_app.MainActivity'), flush=True)
        time.sleep(30)
        print('BOOT', n, shell("logcat -d | grep -E 'MiqatBoot|Displayed com.salahpath|Skipped [0-9]+ frames'"), flush=True)
    print('ALARMS', shell(f"dumpsys alarm | grep -c 'Alarm{{.*{pkg}'"), flush=True)


def fajr():
    tap('الإعدادات', wait=3)
    for _ in range(4):
        if find('أذان الفجر'):
            break
        scroll(600)
    shot('40_settings_fajr')
    tap('أذان الفجر', wait=3, top=True)
    shot('41_fajr_list')
    scroll(900)
    shot('42_fajr_list_more')
    back()
    for _ in range(6):
        if find('اخفي إشعار'):
            break
        scroll(600)
    scroll(300)
    shot('43_hide_row')
    tap('اخفي إشعار', wait=4)
    shot('44_channel_page')
    # The first switch on the page is the channel's own.
    shell('input tap 950 %d' % 600) if not tap('Show notifications', tries=2) else None
    time.sleep(2)
    shot('45_channel_off')
    back()
    shell('cmd statusbar expand-notifications')
    shot('46_shade', 3)
    shell('cmd statusbar collapse')
    print('SERVICE', shell(f'dumpsys activity services {PKG} | grep -E "ServiceRecord|isForeground"'), flush=True)
    print('CHANNEL', shell('dumpsys notification | grep -i "adhan_keepalive" | head -5'), flush=True)


def quiet():
    shell('input keyevent 3')
    time.sleep(3)
    print('SERVICE-HOME', shell(f'dumpsys activity services {PKG} | grep -c KeepAliveService'), flush=True)
    shell('cmd statusbar expand-notifications')
    shot('50_shade_quiet', 3)
    shell('cmd statusbar collapse')
    launch()
    time.sleep(3)
    tap('الإعدادات', wait=3)
    for _ in range(4):
        if find('جاهزية الأذان'):
            break
        scroll(500)
    tap('جاهزية الأذان', wait=3)
    scroll()
    scroll()
    tap('جرّب الأذان', wait=1)
    shell('input keyevent 3')
    shell('input keyevent 26')
    time.sleep(25)
    print('RINGING', shell(f'dumpsys activity services {PKG} | grep -E "ServiceRecord|isForeground"'), flush=True)
    shell('input keyevent 26')
    shell('wm dismiss-keyguard')
    shot('51_ringing_quiet', 3)


if os.environ.get('ONLY') == 'date':
    def date_only():
        step('onboarding', onboarding)
        step('home', home)
        step('widget', widget)
        launch()
        time.sleep(3)
        tap('الإعدادات', wait=3)
        for _ in range(6):
            if find('إشعار الصلاة الجاية'):
                break
            scroll(600)
        scroll(300)
        b = find('إشعار الصلاة الجاية')
        # The card holds the switch (upper half) and the widget row.
        shell(f'input tap {(b[0] + b[2]) // 2} {b[1] + (b[3] - b[1]) // 4}')
        time.sleep(3)
        shot('62_switch_on')
        shell('input keyevent 3')
        shell('cmd statusbar expand-notifications')
        shot('63_shade_next', 3)
        shell('cmd statusbar collapse')
        launch()
        time.sleep(3)
        for _ in range(3):
            scroll(-1500)
        for _ in range(6):
            if find('عصافير'):
                break
            scroll(500)
        scroll(300)
        tap('عصافير', wait=3)
        shot('64_sunrise_setting')
        print('SUNRISE', shell("dumpsys alarm | grep -B2 -A4 SunriseReceiver | head -20"), flush=True)
        # Ring the sunrise now, as the system would.
        subprocess.run(['adb', 'root'], check=False)
        time.sleep(5)
        print('BROADCAST', shell(f'am broadcast -n {PKG}/{PKG.replace(".adhan", ".adhan_app")}.SunriseReceiver --el at $(date +%s)000'), flush=True)
        shell('input keyevent 3')
        shell('cmd statusbar expand-notifications')
        shot('65_sunrise_note', 3)
        print('NOTE', shell('dumpsys notification | grep -E "sunrise_birds|android.title" | head'), flush=True)
    step('date', date_only)
    open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
    sys.exit(0)

if os.environ.get('ONLY') == 'logo':
    def logo_only():
        step('onboarding', onboarding)
        step('home', home)
        # The landing page is on screen very briefly: catch a few frames.
        for i, wait in enumerate([0.2, 0.5, 0.8, 1.1, 1.5]):
            shell(f'am force-stop {PKG}')
            time.sleep(2)
            launch()
            shot(f'60_landing_{i}', wait)
        time.sleep(5)
        shot('61_home')
    step('logo', logo_only)
    open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
    sys.exit(0)

if os.environ.get('ONLY') == 'settings':
    def settings_only():
        step('onboarding', onboarding)
        step('home', home)
        tap('الإعدادات', wait=3)
        shot('66_settings')
        scroll(700)
        shot('67_settings_more')
        scroll(-2000)
        tap('جاهزية الأذان', wait=3)
        scroll()
        scroll()
        shot('68_readiness_bottom')
        # Battery: the notification alone must not play anything.
        shell('input keyevent 4')
        time.sleep(2)
        for _ in range(3):
            if find('إشعار الصلاة الجاية'):
                break
            scroll(500)
        b = find('إشعار الصلاة الجاية')
        tap('إشعار الصلاة الجاية', wait=8)
        print('SERVICE', shell(f'dumpsys activity services {PKG} | grep -c KeepAliveService'), flush=True)
        print('PLAYERS', shell('dumpsys audio | grep -E "state:started" | head'), flush=True)
        print('WAKE', shell('dumpsys power | grep -A6 "Wake Locks:"'), flush=True)
        # And the landing page, frame by frame.
        shell(f'am force-stop {PKG}')
        time.sleep(3)
        shell(f'monkey -p {PKG} -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; '
              'for i in $(seq 10 25); do screencap -p /sdcard/f$i.png; done')
        for i in range(10, 26):
            subprocess.run(['adb', 'pull', f'/sdcard/f{i}.png', f'{OUT}/60_landing_{i}.png'], check=False)
    step('settings', settings_only)
    open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
    sys.exit(0)

if os.environ.get('ONLY') == 'quiet':
    def quiet_only():
        step('onboarding', onboarding)
        step('home', home)
        quiet()
    step('quiet', quiet_only)
    open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
    sys.exit(0)

if os.environ.get('ONLY') == 'fajr':
    def fajr_only():
        step('onboarding', onboarding)
        step('home', home)
        fajr()
    step('fajr', fajr_only)
    open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
    sys.exit(0)

if os.environ.get('ONLY') == 'widget':
    def widget_only():
        step('onboarding', onboarding)
        step('home', home)
        widget()
    step('widget', widget_only)
    sys.exit(0)

for name, fn in [('onboarding', onboarding), ('home', home), ('settings', settings), ('publisher', publisher),
                 ('readiness', readiness), ('ringing', ringing),
                 ('notification', notification), ('widget', widget),
                 ('lockscreen', lockscreen), ('looks', looks), ('speed', speed), ('family', family)]:
    step(name, fn)

open(f'{OUT}/crash.txt', 'w').write(shell('logcat -d -b crash | tail -80'))
