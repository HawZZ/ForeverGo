#!/usr/bin/env python3
"""Build the website in every language. Standard library only.

	python3 tools/site/build.py            write build/site (English at the root, one folder per language)
	python3 tools/site/build.py --serve    the same, then a local preview on http://localhost:8000
	python3 tools/site/build.py --missing  also list every text that has no translation

site/ is the one source and stays English. tools/site/lang/<lang>.json maps each English text to its translation, so a
text whose English changed no longer matches and shows in English. See tools/site/README.md.
"""
import argparse
import functools
import http.server
import json
import pathlib
import posixpath
import re
import shutil
import sys
from collections import Counter
from html import escape, unescape
from html.parser import HTMLParser

ROOT = pathlib.Path(__file__).resolve().parents[2]
SITE = ROOT / 'site'
DATA = pathlib.Path(__file__).resolve().parent
OUT = ROOT / 'build' / 'site'
URL = 'https://forevergo.app/'

# The app's own list and names (LocaleHelper.kt); English stays at the root.
LANGUAGES = {
	'en': 'English', 'da': 'Dansk', 'de': 'Deutsch', 'es': 'Español', 'fr': 'Français', 'it': 'Italiano',
	'pl': 'Polski', 'pt-BR': 'Português (Brasil)', 'ro': 'Română', 'ru': 'Русский', 'uk': 'Українська',
	'ja': '日本語', 'ko': '한국어', 'zh-CN': '简体中文', 'zh-TW': '繁體中文',
}
# Pages where the English version is the one that counts.
BINDING = {'legal.html', 'terms.html', 'privacy.html', 'account-safety.html'}
UI = {
	'label': 'Language',
	'binding': 'This is a translation. The <a>English version</a> applies.',
	'hint': 'Read this page in English',
	'close': 'Close',
}

VOID = {'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'source', 'track', 'wbr'}
INLINE = {'a', 'b', 'br', 'code', 'em', 'i', 'img', 'small', 'span', 'strong', 'svg', 'time'}
OPAQUE = {'script', 'style', 'svg', 'pre', 'code'}
TEXT_ATTRS = {
	'alt', 'aria-label', 'title', 'placeholder',
	'data-alt', 'data-cap', 'data-count', 'data-play', 'data-pause', 'data-empty', 'data-copied', 'data-selected',
}
TEXT_METAS = {'description', 'og:title', 'og:description', 'og:site_name', 'og:image:alt', 'twitter:title', 'twitter:description'}
URL_ATTRS = {'href', 'src', 'poster', 'data-src', 'data-clip'}
ATTR = re.compile(r'''([\w:-]+)\s*=\s*"([^"]*)"''')
TAG = re.compile(r'<(/?)([a-z]+)(\d*)(/?)>')

GLOBE = (
	'<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true">'
	'<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18"/></svg>'
)


class Node:
	def __init__(self, tag, attrs=None, start=0, parent=None):
		self.tag, self.attrs, self.start, self.parent = tag, attrs or {}, start, parent
		self.open_end = self.close_start = self.end = start
		self.children = []

	def walk(self):
		yield self
		for child in self.children: yield from child.walk()


class Tree(HTMLParser):
	"""A small tree that remembers where everything sits in the source, so the rest of the file stays byte for byte."""

	def __init__(self, name, source):
		super().__init__(convert_charrefs=False)
		self.name, self.source = name, source
		self.lines = [0]
		for line in source.splitlines(keepends=True): self.lines.append(self.lines[-1] + len(line))
		self.root = self.at = Node('#root')
		self.feed(source)
		self.close()
		self.root.end = self.root.close_start = len(source)
		if self.at is not self.root: self.fail(f'<{self.at.tag}> is never closed')

	def fail(self, message):
		raise SystemExit(f'{self.name}:{self.getpos()[0]}: {message}')

	def place(self):
		line, column = self.getpos()
		return self.lines[line - 1] + column

	def handle_starttag(self, tag, attrs):
		node = Node(tag, dict(attrs), self.place(), self.at)
		node.open_end = node.close_start = node.end = node.start + len(self.get_starttag_text())
		self.at.children.append(node)
		if tag not in VOID and not self.get_starttag_text().endswith('/>'): self.at = node

	def handle_startendtag(self, tag, attrs):
		self.handle_starttag(tag, attrs)

	def handle_endtag(self, tag):
		if self.at.tag != tag: self.fail(f'</{tag}> closes <{self.at.tag}>')
		self.at.close_start = self.place()
		self.at.end = self.source.index('>', self.at.close_start) + 1
		self.at = self.at.parent

	def text(self, data):
		start = self.place()
		last = self.at.children[-1] if self.at.children else None
		if last and last.tag == '#text' and last.end == start: last.end += len(data)
		else:
			node = Node('#text', None, start, self.at)
			node.end = start + len(data)
			self.at.children.append(node)

	def handle_data(self, data): self.text(data)
	def handle_entityref(self, name): self.text(f'&{name};')
	def handle_charref(self, name): self.text(f'&#{name};')
	def handle_comment(self, data): self.at.children.append(Node('#comment', None, self.place(), self.at))


def has_letters(text):
	return any(char.isalpha() for char in unescape(text))


def clean(text):
	return re.sub(r'[ \t\r\n]+', ' ', text.replace('&quot;', '"')).strip()


class Page:
	def __init__(self, name, source):
		self.name, self.source = name, source
		self.tree = Tree(name, source).root
		self.segments = []  # (start, end, key, tags): the source range, its text and the real tags behind <a>, <a1> ...
		self.attributes = []  # (start, end, key)
		self.find(self.tree)

	def is_inline(self, node):
		if node.tag == '#text': return True
		return node.tag in INLINE and (node.tag in OPAQUE or all(map(self.is_inline, node.children)))

	def find(self, node):
		if node.tag not in ('#text', '#comment', '#root'): self.find_attributes(node)
		if node.tag in ('script', 'style') or node.attrs.get('translate') == 'no': return

		if node.tag == 'textarea':
			at = node.open_end
			for line in self.source[node.open_end:node.close_start].split('\n'):
				if has_letters(line): self.segments.append((at, at + len(line), line, {}))
				at += len(line) + 1
			return
		if node.tag in ('svg', 'pre', 'code'):
			for child in node.children: self.find(child)
			return

		run = []
		for child in [*node.children, None]:
			if child and self.is_inline(child):
				run.append(child)
				continue
			self.add_run(run)
			run = []
			if child: self.find(child)

	def add_run(self, run):
		texts = [node for node in run if node.tag == '#text']
		if any(has_letters(self.source[node.start:node.end]) for node in texts): return self.add_segment(run)

		# Only elements, with nothing or a dot between them: each one is a text of its own.
		for node in run:
			if node.tag != '#text': self.find(node)

	def add_segment(self, run):
		start, end = run[0].start, run[-1].end
		raw = self.source[start:end]
		start += len(raw) - len(raw.lstrip())
		end -= len(raw) - len(raw.rstrip())
		inside = [node for child in run for node in child.walk() if node.tag not in ('#text', '#comment')]
		inside = [node for node in inside if not self.under_svg(node)]
		counts, seen, tags, edits = Counter(node.tag for node in inside), Counter(), {}, []
		for node in inside:
			self.find_attributes(node)
			seen[node.tag] += 1
			name = node.tag + (str(seen[node.tag]) if counts[node.tag] > 1 else '')
			if node.tag in VOID or node.tag == 'svg':
				tags[name] = (node.start, node.end, None)
				edits.append((node.start, node.end, f'<{name}/>'))
			else:
				tags[name] = (node.start, node.open_end, f'</{node.tag}>')
				edits += [(node.start, node.open_end, f'<{name}>'), (node.close_start, node.end, f'</{name}>')]
		self.segments.append((start, end, clean(splice(self.source, edits, start, end)), tags))

	@staticmethod
	def under_svg(node):
		while node := node.parent:
			if node.tag == 'svg': return True
		return False

	def find_attributes(self, node):
		meta = node.tag == 'meta' and (node.attrs.get('name') or node.attrs.get('property')) in TEXT_METAS
		for match in ATTR.finditer(self.source, node.start, node.open_end):
			name, value = match.groups()
			if (name in TEXT_ATTRS or meta and name == 'content') and has_letters(value):
				self.attributes.append((match.start(2), match.end(2), clean(value)))

	def keys(self):
		return [segment[2] for segment in self.segments] + [attribute[2] for attribute in self.attributes]


def splice(source, edits, start=0, end=None):
	out, at = [], start
	for left, right, text in sorted(edits, key=lambda edit: edit[:2]):
		out += [source[at:left], text]
		at = right
	return ''.join(out) + source[at:end]


def tag_errors(key, text):
	"""A translation may move the tags of the English text, but has to keep all of them, and what is in <code>."""
	open_tags = []
	for closing, name, number, empty in TAG.findall(text):
		if empty: continue
		if not closing: open_tags.append(name + number)
		elif not open_tags or open_tags.pop() != name + number: return 'tags are not nested'
	if open_tags: return 'a tag is not closed'
	if Counter(TAG.findall(key)) != Counter(TAG.findall(text)): return 'tags differ from the English'
	if '<' in TAG.sub('', text): return 'a tag that is not in the English'

	code = r'<code\d*>(.*?)</code\d*>'
	if sorted(re.findall(code, key)) != sorted(re.findall(code, text)): return 'text in <code> differs from the English'
	if re.findall(r'\{\w+\}', key) != re.findall(r'\{\w+\}', text): return 'a {placeholder} differs from the English'
	return None


def relative(page, target):
	return posixpath.relpath(target, posixpath.dirname(page) or '.')


def is_canonical(node):
	return node.tag == 'link' and node.attrs.get('rel') == 'canonical'


def address(lang, name):
	folder = '' if lang == 'en' else f'{lang}/'
	return URL + folder + ('' if name == 'index.html' else name)


class Site:
	def __init__(self):
		self.names = sorted(path.relative_to(SITE).as_posix() for path in SITE.rglob('*.html'))
		self.pages = {name: Page(name, (SITE / name).read_text('utf-8')) for name in self.names}
		self.same = set((DATA / 'same.txt').read_text('utf-8').splitlines())
		self.keys = dict.fromkeys([*UI.values(), *(key for page in self.pages.values() for key in page.keys())])
		self.lang = {lang: self.load(lang) for lang in LANGUAGES if lang != 'en'}
		self.lang['en'] = {}
		self.errors = [
			f'{lang}: {error}: {key}' for lang, texts in self.lang.items() for key, text in texts.items()
			if key in self.keys and (error := tag_errors(key, text))
		]

	@staticmethod
	def load(lang):
		path = DATA / 'lang' / f'{lang}.json'
		return {key: text for key, text in json.loads(path.read_text('utf-8')).items() if text} if path.exists() else {}

	def missing(self, lang):
		return [key for key in self.keys if key not in self.lang[lang] and key not in self.same]

	def ui(self, lang, name):
		return self.lang[lang].get(UI[name], UI[name])

	def build(self, lang, name):
		page, texts, edits = self.pages[name], self.lang[lang], []
		source = page.source
		here = name if lang == 'en' else f'{lang}/{name}'

		# Pages keep their place inside the language folder; everything else is shared and one folder further up.
		def link(value):
			if lang == 'en' or re.match(r'[a-z]+:|//|#|/', value) or not value: return value
			path = re.split(r'[?#]', value)[0]
			return value if posixpath.normpath(posixpath.join(posixpath.dirname(name), path)) in self.pages else f'../{value}'

		for node in page.tree.walk():
			for match in ATTR.finditer(source, node.start, node.open_end):
				if match[1] in URL_ATTRS: edits.append((match.start(2), match.end(2), link(match[2])))
		for start, end, key in page.attributes:
			if key in texts: edits.append((start, end, escape(unescape(texts[key]))))

		inner = lambda start, end: splice(source, [edit for edit in edits if start <= edit[0] and edit[1] <= end], start, end)
		for start, end, key, tags in page.segments:
			if key not in texts: continue

			def real(match):
				closing, tag, number, _ = match.groups()
				left, right, close = tags[tag + number]
				return close if closing else inner(left, right)

			text = TAG.sub(real, texts[key])
			edits = [edit for edit in edits if not (start <= edit[0] and edit[1] <= end)] + [(start, end, text)]

		html = splice(source, edits)
		return self.furnish(lang, name, here, html)

	def furnish(self, lang, name, here, html):
		"""The parts every page gets: language links in the head, the language menu, the hint and the translation notice."""
		href = lambda other: relative(here, name if other == 'en' else f'{other}/{name}')
		item = lambda other, extra='': (
			f'<a href="{href(other)}" hreflang="{other}" lang="{other}"'
			+ (' aria-current="true"' if other == lang else '') + f'{extra}>{LANGUAGES[other]}</a>'
		)
		label = escape(self.ui(lang, 'label'))
		hints = lambda other: f' data-hint="{escape(self.ui(other, "hint"))}" data-close="{escape(self.ui(other, "close"))}"'
		head = []
		# The legacy guide redirects to the install page, which owns the language alternates.
		if not any(is_canonical(node) for node in self.pages[name].tree.walk()):
			head.append(f'<link rel="canonical" href="{address(lang, name)}">')
			head += [f'<link rel="alternate" hreflang="{other}" href="{address(other, name)}">' for other in LANGUAGES]
			head += [f'<link rel="alternate" hreflang="x-default" href="{address("en", name)}">']
		head += [f'<script defer src="{relative(here, "js/lang.js")}"></script>']

		desktop = ''.join(f'<li>{item(other, hints(other))}</li>' for other in LANGUAGES)
		mobile = ''.join(f'<li>{item(other)}</li>' for other in LANGUAGES)
		desktop = f'<details class="lang"><summary aria-label="{label}">{GLOBE}</summary><ul>{desktop}</ul></details>'
		mobile = f'<details class="langs"><summary>{GLOBE}<span>{label}</span><b>{LANGUAGES[lang]}</b></summary><ul>{mobile}</ul></details>'

		edits = [
			('<html lang="en">', f'<html lang="{lang}">'),
			('</head>', ''.join(f'\t{line}\n' for line in head) + '</head>'),
			('<details class="menu">', f'{desktop}\n\n\t\t\t<details class="menu">'),
			('</nav>\n\t\t\t</details>', f'\t{mobile}\n\t\t\t\t</nav>\n\t\t\t</details>'),
		]
		if lang != 'en' and name in BINDING:
			notice = self.ui(lang, 'binding').replace('<a>', f'<a href="{href("en")}" hreflang="en">')
			edits.append(('<div class="wrap page">', f'<div class="wrap page">\n\t\t\t<p class="translation">{notice}</p>'))
		for old, new in edits:
			if html.count(old) != 1: raise SystemExit(f'{name}: expected exactly one {old!r}')
			html = html.replace(old, new)
		return html


def shape(html, name):
	"""What has to be the same in every language: elements, ids, links and code."""
	page = Page(name, html)
	nodes = [node for node in page.tree.walk() if not node.tag.startswith('#')]
	tags = Counter((node.tag, node.attrs.get('class'), node.attrs.get('id')) for node in nodes if node.attrs.get('class') != 'translation')
	code = [html[node.open_end:node.close_start] for node in nodes if node.tag == 'code' or node.attrs.get('translate') == 'no']
	return tags, sorted(code), nodes


def check(site, built):
	errors, ids, links, english = [], {}, [], {}
	for (lang, name), html in built.items():
		here = name if lang == 'en' else f'{lang}/{name}'
		tags, code, nodes = shape(html, here)
		if sum(is_canonical(node) for node in nodes) != 1:
			errors.append(f'{here}: expected exactly one canonical link')
		found = [node.attrs['id'] for node in nodes if 'id' in node.attrs]
		if len(found) != len(set(found)): errors.append(f'{here}: an id is used twice')
		ids[here] = set(found)
		outside = []
		for node in nodes:
			if node.attrs.get('http-equiv') == 'refresh': links.append((here, node.attrs['content'].partition('url=')[2]))
			for attr in URL_ATTRS & node.attrs.keys():
				value = node.attrs[attr]
				if not re.match(r'[a-z]+:', value): links.append((here, value))
				elif not value.startswith(URL): outside.append(value)
		if lang == 'en': english[name] = tags, code, sorted(outside)
		else:
			want_tags, want_code, want_outside = english[name]
			if name in BINDING: tags[('a', None, None)] -= 1  # the link in the translation notice
			if +tags != want_tags: errors.append(f'{here}: elements differ from the English page')
			if code != want_code: errors.append(f'{here}: code differs from the English page')
			if sorted(outside) != want_outside: errors.append(f'{here}: outside links differ from the English page')

	for here, value in links:
		path, _, anchor = value.partition('#')
		path = path.split('?')[0]
		target = posixpath.normpath(posixpath.join(posixpath.dirname(here), path)) if path else here
		if target.startswith('..') or not (target in ids or (SITE / target).is_file()): errors.append(f'{here}: dead link {value}')
		elif anchor and anchor not in ids.get(target, ()): errors.append(f'{here}: dead anchor {value}')
	return errors


def main():
	parser = argparse.ArgumentParser()
	parser.add_argument('--missing', action='store_true', help='list every text without a translation')
	parser.add_argument('--serve', action='store_true', help='preview on http://localhost:8000 after the build')
	args = parser.parse_args()

	site = Site()
	built = {} if site.errors else {(lang, name): site.build(lang, name) for lang in LANGUAGES for name in site.names}
	errors = site.errors or check(site, built)
	if errors:
		print('\n'.join(errors), file=sys.stderr)
		raise SystemExit(f'{len(errors)} errors, nothing written')

	shutil.rmtree(OUT, ignore_errors=True)
	shutil.copytree(SITE, OUT, ignore=shutil.ignore_patterns('.DS_Store'))
	for (lang, name), html in built.items():
		path = OUT / name if lang == 'en' else OUT / lang / name
		path.parent.mkdir(parents=True, exist_ok=True)
		path.write_text(html, 'utf-8')

	print(f'{len(built)} pages in {OUT}')
	for lang in LANGUAGES:
		if lang == 'en': continue
		missing, old = site.missing(lang), [key for key in site.lang[lang] if key not in site.keys]
		print(f'{lang}: {len(missing)} of {len(site.keys)} texts missing, {len(old)} no longer used')
		if args.missing: print(''.join(f'\t{key}\n' for key in missing), end='')

	if args.serve:
		handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=OUT)
		print('http://localhost:8000')
		http.server.ThreadingHTTPServer(('127.0.0.1', 8000), handler).serve_forever()


if __name__ == '__main__': main()
