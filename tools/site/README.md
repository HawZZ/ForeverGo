# The website in every language

`site/` is the website in English and the one source. `build.py` writes the site that Pages publishes to `build/site`: English at the root and one folder per language (`/de/`, `/pt-BR/` …). Nothing it writes is committed. It needs Python 3 and nothing else.

```bash
python3 tools/site/build.py            # build and check
python3 tools/site/build.py --serve    # the same, then a preview on http://localhost:8000
python3 tools/site/build.py --missing  # also list every text without a translation
```

Opening `site/index.html` directly still works, but shows no language menu: the build adds it.

## Changing a text

Edit the English page in `site/`. A translation belongs to the exact English text, so the changed text shows in English in the other languages until it is translated again; nothing outdated stays up. `--missing` lists what to translate. Then add the new English text and its translation to `lang/<language>.json` and delete the old line; the build counts the lines that are "no longer used".

- One text is one heading, paragraph, list item, table cell, button or caption, or one `alt`, `aria-label`, page title or description. Links and other markup inside it are written without their attributes: `See <a>Safety</a>`, or `<a1>`, `<a2>` when there are several. A translation keeps all of them and may change their order.
- A text that is the same in every language, such as a phone model, goes on its own line in `same.txt`.
- `translate="no"` on an element keeps its text in English everywhere, as for the prompt on `agent.html`. Text in `<code>` is never translated.
- Names of buttons and screens are the app's own words from `app/src/main/res/values-*`. The settings inside the game are English in every language.
- Texts that a script shows are `data-` attributes in the HTML, listed as `TEXT_ATTRS` in `build.py`.

A new page needs nothing special: copy the header and footer of an existing one. A new language is one line in `LANGUAGES` and one file in `lang/`.

## What stops the build

A translation that lost a link or changed something in `<code>`, a page whose elements, ids, code or outside links differ from the English one, an id used twice, and a dead link or anchor inside the site. The Pages workflow runs this build first, so an error publishes nothing. A missing translation is not an error.
