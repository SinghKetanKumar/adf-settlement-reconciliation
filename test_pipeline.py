"""ADF artifact checks and a local model of the reconciliation contract."""
import json
import unittest
from pathlib import Path

def load(name):
    return json.loads(Path(name+'.json').read_text())['properties']

def commit(feed, ledger, current, lo, hi):
    def window(rows):
        return {k:v for k,v in rows.items() if lo < k <= hi}
    if current not in (lo,hi) or hi < lo or window(feed)!=window(ledger):
        raise ValueError('blocked')
    return hi

class Checks(unittest.TestCase):
    feed = {1:125000,2:75000,3:-125000,5:42000}
    pipeline = load('SettlementIncremental')
    bounds,copy,final = pipeline['activities']

    def test_serial(self):
        self.assertEqual(self.pipeline['concurrency'],1)

    def test_links(self):
        for key in ['inputs','outputs']:
            name=self.copy[key][0]['referenceName']
            self.assertEqual(load(name)['linkedServiceName']['referenceName'],'SandboxSql')

    def test_success_only(self):
        for prev,step in [(self.bounds,self.copy),(self.copy,self.final)]:
            self.assertEqual(step['dependsOn'],[dict(activity=prev['name'],dependencyConditions=['Succeeded'])])

    def test_key(self):
        sink=self.copy['typeProperties']['sink']
        self.assertEqual((sink['writeBehavior'],sink['upsertSettings']['keys']),('upsert',['seq']))

    def test_partial(self):
        with self.assertRaises(ValueError): commit(self.feed,{1:125000},0,0,5)

    def test_mismatch(self):
        with self.assertRaises(ValueError): commit(self.feed,{**self.feed,2:5},0,0,5)

    def test_extra(self):
        with self.assertRaises(ValueError): commit(self.feed,{**self.feed,4:8},0,0,5)

    def test_late_batch(self):
        self.assertEqual(commit({**self.feed,6:8},self.feed,0,0,5),5)

    def test_replay(self):
        self.assertEqual(commit(self.feed,self.feed,5,0,5),5)

    def test_stale(self):
        with self.assertRaises(ValueError): commit(self.feed,self.feed,9,0,5)

    def test_empty(self):
        self.assertEqual(commit({}, {},0,0,0),0)

    def test_net(self):
        self.assertEqual(sum(self.feed.values()),117000)

if __name__ == '__main__':
    unittest.main()
