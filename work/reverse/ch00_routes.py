"""Extract native chapter NPC goal lists and retain the walk / face operations."""
import json
import re

from ch00_export import DEST, layers


def goal_lists(level):
    routes = {}
    for layer, sections in level.items():
        if not layer.startswith('CH00_NPC'):
            continue
        for section in sections:
            if not section['rows']:
                continue
            name = section['name']
            row = section['rows'][0]
            if name == 'NPC':
                actor = row['GUID:s']
                routes[actor] = {}
            elif name == 'StateControl':
                routes[actor]['initial'] = row.get('PatrolIdleStateGoalListName:s','').lower()
            elif re.fullmatch(r'GoalList\d+', name):
                route = next(value for key, value in row.items() if key.startswith('GoalListName'))
                goals = []
                routes[actor][route.lower()] = goals
            elif 'GoalHeader' in name:
                operation = next(value for key, value in row.items() if key.startswith('GoalList') and key.endswith(':d'))
                target = next((value for key, value in row.items() if key.endswith('Target:g')), None)
                if target and operation in (0, 1):
                    goals.append([operation, target])
    return {key: record for key, record in routes.items() if len(record) > 1}


if __name__ == '__main__':
    target = DEST / 'source.json'
    data = json.loads(target.read_bytes())
    data['routes'] = goal_lists(layers())
    target.write_text(json.dumps(data, separators=(',', ':')), encoding='utf8')
    print(len(data['routes']), 'actors with authored routes')

