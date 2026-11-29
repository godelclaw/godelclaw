import itertools
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
import threading
from unittest import mock

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'src'),str(ROOT/'ui/worklog')]
import stream_sink
from stream_lifecycle import TRANSITIONS
from viewer import Reader,clean,lines,save_checkpoint,load_checkpoint,clock,span,command_text,read_all


class ProjectionLaws(unittest.TestCase):
    def test_checkpoint_reconnect_reads_only_new_bytes_and_respects_epoch(self):
        with tempfile.TemporaryDirectory() as d:
            w=stream_sink.Writer(d,'s');w.emit(dict(kind='text.delta',item='i',text='first'));w.flush(2)
            r,p=Reader(d),stream_sink.Projection()
            for event in r.read():p.apply(event)
            checkpoint=Path(d)/'viewers/state.json';epoch=(True,'initial')
            save_checkpoint(checkpoint,r,p,epoch)
            r2,p2=Reader(d),stream_sink.Projection()
            self.assertTrue(load_checkpoint(checkpoint,r2,p2,epoch))
            self.assertEqual(r2.read(),[]);self.assertEqual(p2.sessions,p.sessions)
            w.emit(dict(kind='text.delta',item='i',text='second'));w.flush(2)
            rows=r2.read();self.assertEqual(len(rows),1);p2.apply(rows[0])
            self.assertEqual(next(iter(p2.sessions['s']['items'].values()))['text'],'firstsecond')
            self.assertFalse(load_checkpoint(checkpoint,Reader(d),stream_sink.Projection(),(True,'new')))

    def test_generated_lifecycle_is_the_real_projection_transition(self):
        events={"ProviderText":("text.delta","provider"),"ProviderTool":("tool.forming","provider"),
            "ExecutorStart":("tool.started","executor"),"ExecutorFinish":("tool.finished","executor"),
            "TerminalFinish":("text.snapshot","terminal"),"Interrupt":("attempt.finished","terminal")}
        for (state,event),expected in TRANSITIONS.items():
            with self.subTest(state=state,event=event):
                p=stream_sink.Projection()
                base=dict(producer="p",sequence=1,session="s",item="i",attempt="a",kind="tool.forming")
                p.apply(base)
                key=("a","i",None,"")
                item=p.sessions["s"]["items"][key]
                item.update(lifecycle=state,terminal=state=="Finished")
                kind,source=events[event]
                p.apply({**base,"sequence":2,"kind":kind,"source":source,"text":"x"})
                self.assertEqual(item["lifecycle"],expected)
                before=dict(item)
                self.assertFalse(p.apply({**base,"sequence":2,"kind":kind,"source":source,"text":"x"}))
                self.assertEqual(item,before)

    @unittest.skipUnless(os.environ.get("CETTA_BIN"),"set CETTA_BIN")
    def test_native_table_matches_all_source_rows_exactly(self):
        with tempfile.TemporaryDirectory() as d:
            source=Path(d)/"trace.metta"
            forms=['!(import! &self '+json.dumps(str(ROOT/'src/stream_lifecycle.metta'))+')']
            forms += [f'!(println! (TRACE {s} {e} (display:step {s} {e})))' for s,e in TRANSITIONS]
            source.write_text('\n'.join(forms))
            result=subprocess.run([os.environ['CETTA_BIN'],'--lang','petta',str(source)],capture_output=True,text=True,check=True)
            self.assertEqual([r for r in result.stdout.splitlines() if r.startswith('(TRACE ')],
                [f'(TRACE {s} {e} {t})' for (s,e),t in TRANSITIONS.items()])

    def test_provider_cannot_claim_a_running_execution(self):
        p=stream_sink.Projection()
        p.apply(dict(producer="p",sequence=1,session="s",kind="tool.started",source="provider",item="i",status="running"))
        self.assertNotEqual(next(iter(p.sessions['s']['items'].values()))['status'],'running')

    def test_finished_receipts_do_not_become_uncertain_when_the_worker_exits(self):
        p=stream_sink.Projection();base=dict(producer='p',session='s',pid=1,process_start='fixture')
        p.apply({**base,'sequence':1,'kind':'patch','source':'executor','item':'patch','status':'applied','text':'Success'})
        p.apply({**base,'sequence':2,'kind':'tool.forming','attempt':'a','item':'tool','name':'exec_command'})
        p.apply({**base,'sequence':3,'kind':'attempt.finished','attempt':'a','source':'terminal','status':'completed'})
        p.refresh_owners()
        items=p.sessions['s']['items']
        self.assertEqual(items[('', 'patch',None,'')]['status'],'applied')
        self.assertEqual(items[('a','tool',None,'')]['status'],'proposed')

    def test_terminal_reconciles_missing_and_changed_items(self):
        p=stream_sink.Projection();base=dict(producer="p",session="s",attempt="a")
        p.apply({**base,"sequence":1,"kind":"text.delta","item":"old","channel":"commentary","text":"wrong"})
        p.apply({**base,"sequence":2,"kind":"attempt.finished","source":"terminal","status":"completed",
            "texts":[dict(item="final",channel="commentary",text="correct")]})
        text=[v for v in p.sessions['s']['items'].values() if v.get('channel')]
        self.assertEqual([v['text'] for v in text],['correct'])
        p.apply({**base,"sequence":3,"kind":"text.delta","item":"final","channel":"commentary","text":"late"})
        self.assertEqual(text[0]['text'],'correct')

    def test_epoch_invalidation_reconnect_and_terminal_sanitization(self):
        with tempfile.TemporaryDirectory() as d:
            w=stream_sink.Writer(d,'s')
            w.emit(dict(kind='text.delta',item='i',text='first\x1b[2J'))
            self.assertTrue(w.flush(2))
            a,b=Reader(d),Reader(d)
            self.assertEqual(a.read(),b.read());self.assertEqual(a.read(),[])
            Path(d,'control.json').write_text(json.dumps(dict(enabled=False,epoch='off')))
            self.assertEqual(w.emit(dict(kind='text.delta',item='i',text='hidden')),0)
            Path(d,'control.json').write_text(json.dumps(dict(enabled=True,epoch='new')))
            self.assertEqual(w.emit(dict(kind='text.delta',item='i',text='stale',epoch='initial')),0)
            self.assertEqual(Reader(d).read(),[])
            w.emit(dict(kind='text.delta',item='i',text='new'));w.flush(2)
            self.assertEqual([e['text'] for e in Reader(d).read()],['new'])
        self.assertEqual(clean('old\rnew\x1b[2J\x1b]52;c;SECRET\x07\u202e'), 'new ')

    def test_queue_pressure_preserves_terminal_and_bounds_display(self):
        with tempfile.TemporaryDirectory() as d:
            with mock.patch.object(threading.Thread, 'start'):
                w=stream_sink.Writer(d,'s',capacity=2)
            for n in range(500): w.emit(dict(kind='text.delta',item='i',text='x'*100))
            w.emit(dict(kind='attempt.finished',item='a',attempt='a',status='completed',texts=[]))
            w.worker.start()
            self.assertTrue(w.flush(2))
            rows=read_all(Reader(d))
            self.assertTrue(any(r['kind']=='attempt.finished' for r in rows))
            self.assertTrue(w.dropped or any(r.get('display_gap') for r in rows))
            p=stream_sink.Projection(max_items=4,tail_chars=50)
            for n in range(100):p.apply(dict(producer='p',sequence=n+1,session='s',kind='text.delta',item=str(n),text='x'*100))
            self.assertEqual(len(p.sessions['s']['items']),4)
            self.assertTrue(all(len(v['text'])==50 for v in p.sessions['s']['items'].values()))

    def test_flush_cannot_acknowledge_the_terminal_handoff_gap(self):
        with tempfile.TemporaryDirectory() as d:
            # Reserve a terminal before the consumer starts, then stop its
            # handoff after dict.pop and before queue.put increments the count.
            with mock.patch.object(threading.Thread, 'start'):
                writer = stream_sink.Writer(d, 's', capacity=1)
            writer.emit(dict(kind='text.delta', item='i', text='first'))
            writer.emit(dict(kind='attempt.finished', attempt='a', item='a', status='completed'))
            promoting, release, entered, done = (threading.Event() for _ in range(4))
            put = writer.queue.put_nowait
            results = []

            def handoff(record):
                if record['kind'] == 'attempt.finished':
                    promoting.set()
                    release.wait(5)
                return put(record)

            def flush():
                entered.set()
                results.append(writer.flush(2))
                done.set()

            writer.queue.put_nowait = handoff
            writer.worker.start()
            observer = threading.Thread(target=flush)
            try:
                self.assertTrue(promoting.wait(2))
                observer.start()
                self.assertTrue(entered.wait(2))
                self.assertFalse(done.wait(.1), 'flush acknowledged an unpublished terminal')
            finally:
                release.set()
                if observer.ident is not None:
                    observer.join(3)
            self.assertEqual(results, [True])
            self.assertTrue(any(row['kind'] == 'attempt.finished' for row in read_all(Reader(d))))

    def test_failed_writer_does_not_report_a_successful_flush(self):
        with tempfile.TemporaryDirectory() as d:
            parent = Path(d) / 'file'
            parent.write_text('not a directory')
            writer = stream_sink.Writer(parent / 'stream', 's')
            writer.emit(dict(kind='attempt.finished', attempt='a', item='a', status='completed'))
            until = time.monotonic() + 2
            while not writer.failed and time.monotonic() < until:
                time.sleep(.001)
            self.assertTrue(writer.failed)
            self.assertFalse(writer.flush(2))

    def test_flush_deadline_covers_waiting_for_the_handoff_lock(self):
        with tempfile.TemporaryDirectory() as d:
            writer = stream_sink.Writer(d, 's')
            results, finished = [], threading.Event()

            def observe():
                results.append(writer.flush(0))
                finished.set()

            writer.lock.acquire()
            observer = threading.Thread(target=observe)
            try:
                observer.start()
                self.assertTrue(finished.wait(1), 'the flush deadline did not cover lock contention')
            finally:
                writer.lock.release()
                observer.join(2)
            self.assertEqual(results, [False])


    def test_items_keep_when_they_began_and_executions_how_long_they_ran(self):
        p=stream_sink.Projection();base=dict(producer='p',session='s',attempt='a')
        p.apply({**base,'sequence':1,'time':100.0,'kind':'attempt.open','model':'m'})
        p.apply({**base,'sequence':2,'time':103.0,'kind':'text.delta','item':'1','channel':'commentary','text':'stream'})
        p.apply({**base,'sequence':3,'time':105.0,'kind':'text.reconcile','item':'answer','channel':'commentary','text':'final'})
        p.apply({**base,'sequence':4,'time':105.5,'kind':'attempt.finished','source':'terminal','status':'completed',
                 'texts':[dict(item='answer',channel='commentary',text='final')]})
        p.apply(dict(producer='p',session='s',sequence=5,time=106.0,kind='tool.dispatching',item='t',command="['rest', 60]"))
        p.apply(dict(producer='p',session='s',sequence=6,time=108.5,kind='tool.finished',source='executor',item='t',status='returned'))
        session=p.sessions['s']
        self.assertEqual(session['call_took'],5.5)
        answer=next(v for v in session['items'].values() if v.get('channel')=='commentary')
        self.assertEqual(answer['started'],103.0)
        tool=next(v for v in session['items'].values() if v.get('command'))
        self.assertEqual((tool['started'],tool['dispatched'],tool['updated']),(106.0,106.0,108.5))
        text='\n'.join(lines(p))
        self.assertIn('last call 5.5s',text)
        self.assertIn(clock(106.0)+'  $ (rest 60)  [returned] · 2.5s',text)

    def test_times_and_commands_read_as_issued(self):
        now=time.mktime((2026,10,23,12,0,0,0,0,-1))
        self.assertEqual(clock(now-3600,now),'11:00:00')
        self.assertEqual(clock(now-86400,now),'10-22 12:00')
        self.assertEqual(clock(0),'')
        self.assertEqual([span(s) for s in (0.04,12,185,7300)],['0.0s','12s','3m05s','2h01m'])
        self.assertEqual(command_text("['rest', 3600, 'say \"hi\"\\nthen']"),'(rest 3600 "say \\"hi\\"\\nthen")')
        self.assertEqual(command_text("['send', '3600', ['a', 1]]"),'(send "3600" ("a" 1))')
        for raw in ("cd src && pytest", "[1, 2]", "['unclosed", "[]"):
            self.assertEqual(command_text(raw),raw)

    def test_a_cold_viewer_applies_every_producer_in_time_order(self):
        with tempfile.TemporaryDirectory() as d:
            old,new=stream_sink.Writer(d,'s'),stream_sink.Writer(d,'s')
            for n in range(300):old.emit(dict(kind='text.delta',item='old%d'%n,text='x'))
            old.flush(2)
            new.emit(dict(kind='attempt.finished',attempt='a',source='terminal',status='completed'));new.flush(2)
            written=sum(1 for f in Path(d).glob('*.jsonl') for line in f.read_text().splitlines() if line.strip())
            self.assertGreater(written,2*128)  # more than one bounded pass per file
            events=read_all(Reader(d))
            self.assertEqual(len(events),written)
            self.assertEqual([e['time'] for e in events],sorted(e['time'] for e in events))
            p=stream_sink.Projection()
            for event in events:p.apply(event)
            self.assertEqual(p.sessions['s']['status'],'ready')
            self.assertGreaterEqual(p.sessions['s']['updated'],max(i['updated'] for i in p.sessions['s']['items'].values()))

class ProjectionReplay(unittest.TestCase):
    def test_replay_does_not_duplicate_distinct_occurrences(self):
        p = stream_sink.Projection()
        e = dict(producer="p", sequence=1, session="s", attempt="a",
                 kind="text.delta", item="m", part=0, channel="commentary", text="same")
        self.assertTrue(p.apply(e))
        self.assertFalse(p.apply(e))
        p.apply({**e, "sequence": 2, "item": "other"})
        self.assertEqual([i["text"] for i in p.sessions["s"]["items"].values()], ["same", "same"])
        p.apply({**e, "sequence": 3, "kind": "text.reconcile", "item": "final", "text": "authoritative"})
        self.assertEqual([i["text"] for i in p.sessions["s"]["items"].values()], ["authoritative"])

    def test_storage_keeps_long_text_and_closing_viewer_is_irrelevant(self):
        with tempfile.TemporaryDirectory() as d:
            w = stream_sink.Writer(d, "session")
            text = "λ" * 10000
            self.assertEqual(w.emit(dict(kind="text.delta", item="m", text=text)), 1)
            self.assertTrue(w.flush(2))
            saved = json.loads(w.path.read_text().splitlines()[0])
            self.assertEqual(saved["text"], text)


if __name__=='__main__':unittest.main()
