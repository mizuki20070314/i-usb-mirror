#!/usr/bin/env python3
import sys
from pathlib import Path


def extract_swift_raw_string(text: str) -> str:
    start_marker = '#"""'
    end_marker = '"""#'
    start = text.find(start_marker)
    if start == -1:
        raise SystemExit('ViewerHTML.swift: start marker #""" not found')
    start += len(start_marker)
    # Swift raw string literal: content starts after the opening marker line break.
    if text.startswith('\n', start):
        start += 1
    elif text.startswith('\r\n', start):
        start += 2
    end = text.find(end_marker, start)
    if end == -1:
        raise SystemExit('ViewerHTML.swift: end marker """# not found')
    # Swift strips the indentation-baseline closing line; our literal is not indented,
    # so the content ends right before the closing marker, optionally preceded by a newline
    # that belongs to the literal content. Keep exact bytes between markers minus the
    # single leading newline we skipped.
    content = text[start:end]
    return content


def normalize(s: str) -> str:
    # Compare textually robust to CRLF/LF differences.
    return s.replace('\r\n', '\n')


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    html_path = root / 'web' / 'index.html'
    swift_path = root / 'MirrorCore' / 'Sources' / 'MirrorCore' / 'ViewerHTML.swift'

    html = html_path.read_text(encoding='utf-8')
    swift = swift_path.read_text(encoding='utf-8')
    embedded = extract_swift_raw_string(swift)

    if normalize(embedded) == normalize(html):
        print('OK: web/index.html and ViewerHTML.page are identical')
        return 0

    # Show a small diagnostic.
    a = normalize(embedded)
    b = normalize(html)
    min_len = min(len(a), len(b))
    i = 0
    while i < min_len and a[i] == b[i]:
        i += 1
    print('ERROR: web/index.html and ViewerHTML.page differ', file=sys.stderr)
    print(f'First difference at index {i} (embedded len={len(a)}, html len={len(b)})', file=sys.stderr)
    start = max(0, i - 60)
    end = min(min_len, i + 60)
    print('--- embedded ---', file=sys.stderr)
    print(a[start:end], file=sys.stderr)
    print('--- html ---', file=sys.stderr)
    print(b[start:end], file=sys.stderr)
    return 1


if __name__ == '__main__':
    raise SystemExit(main())
