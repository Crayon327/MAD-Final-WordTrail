"""Rebuild the browser entry point using only the Python standard library."""
from pathlib import Path
import base64,json,re,sys

src=Path(__file__).resolve().parent
root=src.parent
native=root/'WordTrail'
def read(name):
    return (src/name).read_text(encoding='utf8')
def svg(name):
    # Git may convert a text SVG between LF and CRLF. Normalize it just like
    # the CSS and JavaScript before Base64 encoding. Keep PNG bytes untouched.
    data=read(name).encode('utf-8')
    return 'data:image/svg+xml;base64,'+base64.b64encode(data).decode('ascii')
def js(value):
    return json.dumps(value,ensure_ascii=False,separators=(',',':')).replace('<','\\u003c')

def build():
    text=(native/'Lexicon.swift').read_text(encoding='utf8')
    line=re.search(r'Urban parks.*walk\.',text).group(0)
    words=json.loads((native/'Words.json').read_text(encoding='utf8'))
    entries=dict(MARK=svg('mark.svg'),LANDSCAPE=svg('valley.svg'),TEXT=js(line),
                 PASSAGE=base64.b64encode((native/'Passage.png').read_bytes()).decode(),
                 STYLE=read('style.css'),WORDS=js(words),MODEL=read('model.js'),
                 RECOGNITION=read('recognition.js'),VIEW=read('view.js'),ACTIONS=read('actions.js'))
    output=re.sub(r'%%([A-Z]+)%%',lambda m:entries[m[1]],read('index.template.html'))
    dest=root/'打开词径.html'
    if '--check' in sys.argv:
        if not dest.is_file() or dest.read_text(encoding='utf8')!=output:
            raise SystemExit('Browser entry point is out of date. Run python3 -B Web/build.py '
                             'and commit the regenerated 打开词径.html with its sources.')
    else:
        dest.write_bytes(output.encode('utf8'))
    print('Web entry point matches source and',len(words),'words')
if __name__=='__main__':build()
