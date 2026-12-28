#!/usr/bin/env python3
"""Fills the page of the iPhone app in App Store Connect and sends it to review: texts, pictures, categories, age answers, price, countries, build.
Runs at GitHub (.github/workflows/listing.yml) with the key of the account, so nobody has to sign in. Four things Apple keeps for its own web pages:
the app record, the app group, the privacy answers and the trader status.

  store.py check   the texts and the pictures against Apple's limits. No key and no network
  store.py look    what Apple holds now. Changes nothing
  store.py fill    brings the page to what store/ios says. Never submits
  store.py send    submits the version for review

RIGHTS=yes is the owner's own word that he may show the third-party content; without it that answer is left alone, and nothing is submitted before it is given.
The runs of a public repository are read by everybody: names, addresses and passwords are never printed."""
import base64, hashlib, json, os, pathlib, struct, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
HOME = pathlib.Path(os.environ.get('PAGE') or ROOT / 'store' / 'ios')
SHOTS = pathlib.Path(os.environ.get('PICTURES') or ROOT / 'pictures')
BASE = os.environ.get('ASC_BASE', 'https://api.appstoreconnect.apple.com')
SIZES = {'APP_IPHONE_67': ('iphone-6.9', (1320, 2868)), 'APP_IPHONE_61': ('iphone-6.3', (1206, 2622)), 'APP_IPAD_PRO_3GEN_129': ('ipad-13', (2064, 2752))}
LIMITS = {'name': 30, 'subtitle': 30, 'promo': 170, 'keywords': 100, 'description': 4000, 'notes': 4000}
OPEN = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'}


def say(*a): print(*a, flush=True)
def stop(why): say('::error::' + why); sys.exit(1)


def page():
    p = json.loads((HOME / 'page.json').read_text(encoding='utf-8'))
    for k in ('description', 'notes'): p[k] = (HOME / f'{k}.txt').read_text(encoding='utf-8').strip()
    return p


# ---------------------------------------------------------------- before anything is sent
def picture(f):
    """width, height, and whether it has see-through parts, which Apple refuses"""
    b = f.read_bytes()
    if b[:8] == b'\x89PNG\r\n\x1a\n': return struct.unpack('>II', b[16:24]) + (b[25] in (4, 6),)
    at = 2
    while b[:2] == b'\xff\xd8' and at < len(b):
        kind, size = b[at + 1], struct.unpack('>H', b[at + 2:at + 4])[0]
        if kind in (0xC0, 0xC1, 0xC2): h, w = struct.unpack('>HH', b[at + 5:at + 9]); return w, h, False
        at += 2 + size
    stop(f'{f.name} is neither PNG nor JPEG')


def shots(kind):
    d = SHOTS / SIZES[kind][0]
    return sorted((f for f in d.iterdir() if f.suffix.lower() in ('.png', '.jpg', '.jpeg')), key=lambda f: int(f.stem)) if d.is_dir() else []


def check(p):
    wrong = [f'{k}: {len(p[k])} of {n}' for k, n in LIMITS.items() if not 0 < len(p[k]) <= n]
    for kind, (folder, size) in SIZES.items():
        files = shots(kind)
        if not 1 <= len(files) <= 10: wrong.append(f'{folder}: {len(files)} pictures')
        for f in files:
            w, h, holes = picture(f)
            if (w, h) != size or holes: wrong.append(f'{folder}/{f.name}: {w}x{h}{", see-through" if holes else ""}')
    if wrong: stop('; '.join(wrong))
    say('whole:', ', '.join(f'{k} {len(p[k])}/{n}' for k, n in LIMITS.items()), '| pictures', [len(shots(k)) for k in SIZES])


# ---------------------------------------------------------------- Apple
def token():
    """signed with openssl, so nothing has to be installed. Good for twenty minutes, made again after fifteen"""
    if token.at > time.time() - 900: return token.text
    code = lambda b: base64.urlsafe_b64encode(b).rstrip(b'=')
    now = int(time.time())
    body = code(json.dumps({'alg': 'ES256', 'kid': os.environ['KEY'], 'typ': 'JWT'}).encode()) + b'.' + \
        code(json.dumps({'iss': os.environ['ISSUER'], 'iat': now, 'exp': now + 1190, 'aud': 'appstoreconnect-v1'}).encode())
    with tempfile.TemporaryDirectory() as d:
        f = pathlib.Path(d) / 'k.p8'; f.touch(mode=0o600); f.write_text(os.environ['P8'].strip() + '\n')
        der = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(f)], input=body, capture_output=True, check=True).stdout
    at, parts = 2 + (der[1] > 127), []
    for _ in range(2): n = der[at + 1]; parts.append(der[at + 2:at + 2 + n].lstrip(b'\0').rjust(32, b'\0')); at += 2 + n
    token.at, token.text = time.time(), (body + b'.' + code(b''.join(parts))).decode()
    return token.text
token.at = 0


def ask(how, path, body=None, missing=False):
    url = path if path.startswith('http') else BASE + (path if path.startswith('/v') else '/v1/' + path)
    for t in range(6):
        r = urllib.request.Request(url, method=how, data=json.dumps(body).encode() if body is not None else None,
                                   headers={'Authorization': 'Bearer ' + token(), 'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(r, timeout=60) as a: b = a.read(); return json.loads(b) if b else {}
        except urllib.error.HTTPError as e:
            text = e.read().decode('utf-8', 'replace')
            if e.code == 404 and missing: return None
            if e.code in (429, 500, 502, 503, 504) and t < 5: time.sleep(4 * (t + 1)); continue
            try: said = '; '.join(f"{x.get('title')} {x.get('detail')} {(x.get('source') or {}).get('pointer', '')}" for x in json.loads(text)['errors'])
            except (ValueError, KeyError): said = text[:300]
            stop(f'{how} {urllib.parse.urlparse(url).path}: {e.code} {said}')
        except (urllib.error.URLError, TimeoutError) as e:
            if t == 5: stop(f'{how} {url.split("?")[0]}: {e}')
            time.sleep(4 * (t + 1))


def all_of(path):
    out, at = [], path
    while at: a = ask('GET', at); out += a['data']; at = (a.get('links') or {}).get('next')
    return out


def one(kind, id): return {'data': {'type': kind, 'id': id}}
def make(kind, attributes=None, **to):
    d = {'type': kind}
    if attributes: d['attributes'] = attributes
    if to: d['relationships'] = to
    return ask('POST', kind, {'data': d})['data']
def change(kind, id, attributes=None, **to):
    d = {'type': kind, 'id': id}
    if attributes: d['attributes'] = attributes
    if to: d['relationships'] = to
    return ask('PATCH', f'{kind}/{id}', {'data': d})
def state(x): return x['attributes'].get('appVersionState') or x['attributes'].get('state') or x['attributes'].get('appStoreState')


def the_app(bundle):
    found = [a for a in ask('GET', 'apps?filter[bundleId]=' + bundle)['data'] if a['attributes']['bundleId'] == bundle]
    if not found: stop(f'{bundle} has no page at Apple yet: Apps, then +, then New App')
    return found[0]


def editable(app, needed=True):
    v = [x for x in ask('GET', f'apps/{app}/appStoreVersions?filter[platform]=IOS&limit=20')['data'] if state(x) in OPEN]
    if not v and needed: stop('no version is open for changes: it is in review, or out already')
    return v[0] if v else None


def the_build(app, p):
    for b in ask('GET', f"builds?filter[app]={app}&filter[version]={p['build']}&filter[preReleaseVersion.version]={p['version']}&limit=5")['data']:
        if not b['attributes'].get('expired'): return b
    return None


# ---------------------------------------------------------------- what the page holds
def words(app, version, p):
    info = [i for i in ask('GET', f'apps/{app}/appInfos')['data'] if state(i) in OPEN][0]
    change('appInfos', info['id'], primaryCategory=one('appCategories', p['primary']), secondaryCategory=one('appCategories', p['secondary']))
    title = {'name': p['name'], 'subtitle': p['subtitle'], 'privacyPolicyUrl': p['privacy']}
    text = {'description': p['description'], 'keywords': p['keywords'], 'promotionalText': p['promo'], 'supportUrl': p['support'], 'marketingUrl': p['marketing']}
    spots = []
    for kind, owner, owned, new in (('appInfoLocalizations', info, 'appInfo', title), ('appStoreVersionLocalizations', version, 'appStoreVersion', text)):
        here = [x for x in ask('GET', f"{owner['type']}/{owner['id']}/{kind}")['data'] if x['attributes']['locale'] == p['locale']]
        if here: change(kind, here[0]['id'], new); spots.append(here[0]['id'])
        else: spots.append(make(kind, {'locale': p['locale'], **new}, **{owned: one(owner['type'], owner['id'])})['id'])
    change('ageRatingDeclarations', ask('GET', f"appInfos/{info['id']}/ageRatingDeclaration")['data']['id'], p['age'])
    change('appStoreVersions', version['id'], {'versionString': p['version'], 'copyright': p['copyright'], 'releaseType': 'AFTER_APPROVAL', 'usesIdfa': False})
    say('texts, categories, age answers: written')
    return spots[1]


def pictures(spot):
    sets = {s['attributes']['screenshotDisplayType']: s['id'] for s in ask('GET', f'appStoreVersionLocalizations/{spot}/appScreenshotSets?limit=50')['data']}
    for kind, (folder, _) in SIZES.items():
        files = shots(kind); sums = [hashlib.md5(f.read_bytes()).hexdigest() for f in files]
        box = sets.get(kind) or make('appScreenshotSets', {'screenshotDisplayType': kind}, appStoreVersionLocalization=one('appStoreVersionLocalizations', spot))['id']
        there = ask('GET', f'appScreenshotSets/{box}/appScreenshots?limit=50')['data']
        good = [(x['attributes'].get('assetDeliveryState') or {}).get('state') in ('COMPLETE', 'UPLOAD_COMPLETE') for x in there]
        if all(good) and [x['attributes'].get('sourceFileChecksum') for x in there] == sums: say(folder, 'there already'); continue
        for x in there: ask('DELETE', f"appScreenshots/{x['id']}")
        ids = []
        for f, md5 in zip(files, sums):
            b = f.read_bytes(); s = make('appScreenshots', {'fileName': f.name, 'fileSize': len(b)}, appScreenshotSet=one('appScreenshotSets', box)); ids.append(s['id'])
            for o in s['attributes']['uploadOperations']:
                part = urllib.request.Request(o['url'], method=o['method'], data=b[o['offset']:o['offset'] + o['length']], headers={h['name']: h['value'] for h in o['requestHeaders']})
                for t in range(4):
                    try: urllib.request.urlopen(part, timeout=120).read(); break
                    except (urllib.error.URLError, TimeoutError):
                        if t == 3: raise
                        time.sleep(5)
            change('appScreenshots', s['id'], {'uploaded': True, 'sourceFileChecksum': md5})
        ask('PATCH', f'appScreenshotSets/{box}/relationships/appScreenshots', {'data': [{'type': 'appScreenshots', 'id': i} for i in ids]})
        for _ in range(60):
            now = [(x['attributes'].get('assetDeliveryState') or {}) for x in ask('GET', f'appScreenshotSets/{box}/appScreenshots?limit=50')['data']]
            if any(n.get('state') == 'FAILED' for n in now): stop(f"{folder}: {[e.get('description') for n in now for e in n.get('errors') or []]}")
            if len(now) == len(files) and all(n.get('state') == 'COMPLETE' for n in now): break
            time.sleep(float(os.environ.get('PAUSE', 6)))
        say(folder, len(files), 'sent')


def shop(app, p):
    """free, everywhere but in the countries that are left out"""
    if not (ask('GET', f'apps/{app}/appPriceSchedule', missing=True) or {}).get('data'):
        free = [x for x in all_of(f'apps/{app}/appPricePoints?filter[territory]=USA&limit=200') if float(x['attributes']['customerPrice']) == 0][0]['id']
        ask('POST', 'appPriceSchedules', {'data': {'type': 'appPriceSchedules', 'relationships': {'app': one('apps', app), 'baseTerritory': one('territories', 'USA'),
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${free}'}]}}},
            'included': [{'type': 'appPrices', 'id': '${free}', 'attributes': {'startDate': None}, 'relationships': {'appPricePoint': one('appPricePoints', free)}}]})
    old = (ask('GET', f'apps/{app}/appAvailabilityV2', missing=True) or {}).get('data')
    if old:
        for t in all_of(f"/v2/appAvailabilities/{old['id']}/territoryAvailabilities?include=territory&limit=200"):
            want = t['relationships']['territory']['data']['id'] not in p['without']
            if bool(t['attributes'].get('available')) != want: change('territoryAvailabilities', t['id'], {'available': want})
    else:
        lands = [t['id'] for t in all_of('territories?limit=200')]
        ask('POST', '/v2/appAvailabilities', {'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True}, 'relationships': {
            'app': one('apps', app), 'territoryAvailabilities': {'data': [{'type': 'territoryAvailabilities', 'id': '${%s}' % t} for t in lands]}}},
            'included': [{'type': 'territoryAvailabilities', 'id': '${%s}' % t, 'attributes': {'available': t not in p['without']},
                          'relationships': {'territory': one('territories', t)}} for t in lands]})
    say('free, everywhere but', p['without'])


def reviewer(app, version, p):
    """who answers Apple's questions is taken from the owner's other app; the account and its password come from the settings of the repository, or are typed at Apple"""
    old = (ask('GET', f"appStoreVersions/{version['id']}/appStoreReviewDetail", missing=True) or {}).get('data')
    new = {'notes': p['notes'], 'demoAccountRequired': True}
    who = ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail')
    if not old or not all(old['attributes'].get(k) for k in who):
        for other in ask('GET', 'apps?limit=20')['data']:
            if other['id'] == app: continue
            for v in ask('GET', f"apps/{other['id']}/appStoreVersions?limit=5")['data']:
                d = (ask('GET', f"appStoreVersions/{v['id']}/appStoreReviewDetail", missing=True) or {}).get('data')
                if d and all(d['attributes'].get(k) for k in who): new.update({k: d['attributes'][k] for k in who}); break
            if who[0] in new: break
    for k, env in (('demoAccountName', 'REVIEW_ACCOUNT'), ('demoAccountPassword', 'REVIEW_PASSWORD')):
        if os.environ.get(env): new[k] = os.environ[env]
    if old: change('appStoreReviewDetails', old['id'], new)
    else: make('appStoreReviewDetails', new, appStoreVersion=one('appStoreVersions', version['id']))
    a = {**(old or {}).get('attributes', {}), **new}
    say('notes for the reviewer: written; contact', 'there' if all(a.get(k) for k in who) else 'MISSING', '| account', 'there' if a.get('demoAccountName') and a.get('demoAccountPassword') else 'MISSING')


def fill(p):
    check(p); app = the_app(p['bundle'])['id']; version = editable(app)
    pictures(words(app, version, p)); shop(app, p); reviewer(app, version, p)
    if os.environ.get('RIGHTS') == 'yes': change('apps', app, {'contentRightsDeclaration': 'USES_THIRD_PARTY_CONTENT'}); say('content rights: as the owner said')
    b = the_build(app, p); until = time.time() + 60 * int(os.environ.get('WAIT') or 0)  # Apple looks at a new build for a while before it may be chosen
    while (not b or b['attributes']['processingState'] == 'PROCESSING') and time.time() < until: time.sleep(30); b = the_build(app, p)
    if b and b['attributes']['processingState'] == 'VALID': ask('PATCH', f"appStoreVersions/{version['id']}/relationships/build", one('builds', b['id'])); say('build', p['build'], 'chosen')
    else: say('build', p['build'], 'is', b['attributes']['processingState'] if b else 'not there yet')
    look(p)


def look(p):
    a = the_app(p['bundle']); app = a['id']; ready = True
    for v in ask('GET', f'apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5')['data']:
        b = (ask('GET', f"appStoreVersions/{v['id']}/build", missing=True) or {}).get('data')
        d = ((ask('GET', f"appStoreVersions/{v['id']}/appStoreReviewDetail", missing=True) or {}).get('data') or {}).get('attributes', {})
        say('version', v['attributes']['versionString'], state(v), '| build', b['attributes']['version'] if b else None, '|', v['attributes'].get('releaseType'))
        if state(v) in OPEN: ready = bool(b and d.get('demoAccountName') and d.get('demoAccountPassword') and d.get('contactPhone') and a['attributes'].get('contentRightsDeclaration'))
    say('content rights:', a['attributes'].get('contentRightsDeclaration'))
    for s in ask('GET', f'reviewSubmissions?filter[app]={app}&limit=5')['data']: say('review', s['attributes']['state'], s['attributes'].get('submittedDate'))
    return ready


def send(p):
    app = the_app(p['bundle'])['id']; version = editable(app)
    if not look(p): stop('something is still missing: the build, the account of the reviewer with its password, or the word on content rights')
    waiting = [s for s in ask('GET', f'reviewSubmissions?filter[app]={app}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW')['data']]
    s = waiting[0] if waiting else make('reviewSubmissions', {'platform': 'IOS'}, app=one('apps', app))
    if not ask('GET', f"reviewSubmissions/{s['id']}/items")['data']: make('reviewSubmissionItems', reviewSubmission=one('reviewSubmissions', s['id']), appStoreVersion=one('appStoreVersions', version['id']))
    change('reviewSubmissions', s['id'], {'submitted': True}); say('SENT TO REVIEW'); look(p)


if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else 'check'
    dict(check=check, look=look, fill=fill, send=send)[what](page() if what != 'look' or not os.environ.get('BUNDLE') else {'bundle': os.environ['BUNDLE']})
