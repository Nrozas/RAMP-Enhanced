#!/usr/bin/env python3
"""Validate complete English/Spanish catalog coverage and interpolation placeholders.
This check does not compile or launch the application.
"""
from collections import Counter
import json
from pathlib import Path
import re
import sys

CATALOG = Path(__file__).resolve().parents[1] / 'app/RAMP/Localizable.xcstrings'
FORMAT = re.compile(r'%(?:\d+\$)?(?:@|lld|llu|ld|lu|d|u|f|s|[0-9.]+f)')


def units(node, path=()):
    found = {}
    if isinstance(node, dict):
        if 'stringUnit' in node:
            found[path] = node['stringUnit']['value']
        for name, child in node.items():
            if name != 'stringUnit':
                found.update(units(child, path + (name,)))
    elif isinstance(node, list):
        for index, child in enumerate(node):
            found.update(units(child, path + (str(index),)))
    return found


def main():
    catalog = json.loads(CATALOG.read_text())
    errors = []
    for key, entry in catalog['strings'].items():
        localizations = entry.get('localizations', {})
        if not all(language in localizations for language in ['en', 'es']):
            errors.append(f'{key}: missing English or Spanish')
            continue
        english, spanish = (units(localizations[language]) for language in ['en', 'es'])
        if not english or english.keys() != spanish.keys():
            errors.append(f'{key}: missing strings or mismatched plural/substitution structure')
            continue
        for path, value in english.items():
            if Counter(FORMAT.findall(value)) != Counter(FORMAT.findall(spanish[path])):
                errors.append(f'{key} {path}: mismatched format placeholders')
    if errors:
        print('\n'.join(errors), file=sys.stderr)
        return 1
    print(f"Validated {len(catalog['strings'])} entries: English/Spanish coverage, plural structure and placeholders.")
    return 0


if __name__ == '__main__':
    sys.exit(main())
