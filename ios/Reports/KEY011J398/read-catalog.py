from pathlib import Path
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[3]
CATALOG = 'ios/Taption/UX/Release/KeyboardShortcutCatalog.swift'


def records(text, kind):
    for match in re.finditer(r'\b' + kind + r'\(', text):
        start = match.end()
        depth, quoted, escaped = 1, False, False
        for index in range(start, len(text)):
            char = text[index]
            if quoted:
                if escaped:
                    escaped = False
                elif char == '\\':
                    escaped = True
                elif char == '"':
                    quoted = False
            elif char == '"':
                quoted = True
            elif char == '(':
                depth += 1
            elif char == ')':
                depth -= 1
                if depth == 0:
                    yield text[start:index]
                    break
        else:
            raise ValueError('Unclosed ' + kind)


def string(text, key):
    return json.loads(re.search(r'\b' + key + r':\s*("(?:[^"\\]|\\.)*")', text)[1])


def read_catalog():
    source = (ROOT / CATALOG).read_text()
    declaration = source.split('nonisolated static let shortcuts: [Shortcut] = [', 1)[1]
    declaration = declaration.split('// MARK: - Derivation 1', 1)[0]
    declaration = re.sub(r'//[^\n]*', '', declaration)
    result = []
    for row in records(declaration, 'Shortcut'):
        bindings = []
        for binding in records(row, 'Binding'):
            character = re.search(r'input:\s*\.character\(("(?:[^"\\]|\\.)*")\)', binding)
            availability = re.search(r'availability:\s*\.(\w+)', binding)
            modifiers = re.search(r'modifiers:\s*\[([^]]*)\]', binding)
            priority = re.search(r'wantsPriorityOverSystemBehavior:\s*(true|false)', binding)
            bindings.append({
                'id': string(binding, 'id'),
                'host': re.search(r'host:\s*\.(\w+)', binding)[1],
                'input': {'character': json.loads(character[1])} if character else
                         re.search(r'input:\s*\.(\w+)', binding)[1],
                'modifiers': re.findall(r'\.(\w+)', modifiers[1]) if modifiers else [],
                'availability': availability[1] if availability else 'always',
                'wants_priority_over_system_behavior': priority[1] == 'true' if priority else True,
            })
        result.append({
            'id': string(row, 'id'),
            'section': string(row, 'sectionID'),
            'keys': json.JSONDecoder().raw_decode(row[re.search(r'keys:\s*', row).end():])[0],
            'title_key': string(row, 'titleKey'),
            'title_en': string(row, 'titleFallback'),
            'bindings': bindings,
        })
    return result


if __name__ == '__main__':
    print(json.dumps({'revision': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip(),
                      'catalog_sha256': hashlib.sha256((ROOT / CATALOG).read_bytes()).hexdigest(),
                      'shortcuts': read_catalog()}, ensure_ascii=False))
