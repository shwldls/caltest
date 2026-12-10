import test from 'node:test';
import assert from 'node:assert/strict';
import { DRUGS, ROOMS, QuestSession, calculate, defaultDilutions, format, formatAnswer, parseAnswer, roundAnswer, validateDilutions } from '../core.mjs';

// Independently worked final rates, in room/mission order and mL/hr.
const expected = [
  [20, 4.5], [10, 33.3, 16.7], [7, 4.2],
  [25, 12.5], [10.5], [6, 18],
  [8], [8.3], [9, 4.5],
  [9], [15], [2, 3],
];
test('all twenty prescriptions produce independently verified rates', () => {
  assert.deepEqual(ROOMS.map(room => room.steps.length), expected.map(row => row.length));
  assert.deepEqual(ROOMS.map(room => room.id), expected.map((_, index) => index));
  const mix = defaultDilutions();
  for (const [r,room] of ROOMS.entries()) for (const [i,step] of room.steps.entries()) {
    assert.equal(calculate(room,step,mix).answer, expected[r][i], `${room.title} / ${DRUGS[step.drug].name}`);
  }
});
test('mass conversion, weight and time bases are not interchangeable', () => {
  const mix = defaultDilutions();
  assert.equal(calculate(ROOMS[0],ROOMS[0].steps[0],mix).concentration,30);
  assert.equal(calculate(ROOMS[2],ROOMS[2].steps[0],mix).hourlyDose,28);
  assert.equal(calculate(ROOMS[2],ROOMS[2].steps[1],mix).hourlyDose,210);
  assert.equal(calculate(ROOMS[1],ROOMS[1].steps[0],mix).hourlyDose,10);
});
test('custom dilution propagates to rate, displayed mixture, hints and explanation', () => {
  const mix=defaultDilutions(); mix.norepi={amount:8,volume:100};
  const out=calculate(ROOMS[0],ROOMS[0].steps[0],mix);
  assert.equal(out.answer,7.5); assert.equal(out.mixLabel,'8 mg / 최종 100 mL');
  assert.match(out.hints[2],/8000 ÷ 100/); assert.match(out.explanation,/농도 약 80 mcg\/mL/);
  mix.amio={amount:450,volume:250};
  assert.equal(calculate(ROOMS[1],ROOMS[1].steps[1],mix).answer,33.3);
});
test('custom mixture values remain visible and rounding works at decimal ties', () => {
  const mix = defaultDilutions();
  mix.vaso = { amount: 0.00001, volume: 100 };
  const out = calculate(ROOMS[0], ROOMS[0].steps[1], validateDilutions(mix));
  assert.equal(out.mixLabel, '0.00001 units / 최종 100 mL');
  assert.match(out.explanation, /농도 약 0\.0000001 units\/mL/);
  assert.equal(format(0.00001), '0.00001');
  for (const [raw, rounded] of [[1.24,1.2],[1.25,1.3],[16.65,16.7],[9.95,10],[0.05,0.1],[0.04,0]]) assert.equal(roundAnswer(raw), rounded);
  assert.equal(formatAnswer(20), '20.0');
  assert.equal(formatAnswer(33.3), '33.3');
  mix.vaso.amount = 0.1234567890123;
  assert.throws(() => validateDilutions(mix), /유효숫자 12자리/);
});
test('unsafe and malformed input cannot turn into a positive submitted answer', () => {
  for(const v of ['', ' ', '0', '-5', 'NaN', 'Infinity', '1e3', '0x10', '1,2', '2.3.4', 'abc', null, undefined]) assert.equal(parseAnswer(v),null,String(v));
  assert.equal(parseAnswer('37.50'),37.5); assert.equal(parseAnswer('.5'),.5);
  for(const value of [0,-1,Infinity,NaN,1000001,'4',null]) {
    const mix=defaultDilutions();mix.norepi.amount=value;
    assert.throws(()=>validateDilutions(mix));
  }
  assert.throws(()=>validateDilutions({}));
});
test('every room can progress through dialogue, wrong answer, retry, all prescriptions and completion', () => {
  const quest=new QuestSession();
  for(const [r,room] of ROOMS.entries()) {
    quest.choose(r);
    for(const [i,step] of room.steps.entries()) {
      assert.equal(quest.phase,'intro'); assert.equal(quest.stepIndex,i);
      assert.equal(quest.submit(expected[r][i]).status,'inactive');
      for(let line=0;line<step.lines.length;line++) { assert.equal(quest.lineIndex,line);quest.advance(); }
      assert.equal(quest.phase,'mission');
      assert.equal(quest.submit('').status,'invalid'); assert.equal(quest.attempts,0);
      assert.equal(quest.submit('999').status,'incorrect'); assert.equal(quest.phase,'mission');
      assert.ok(quest.hint()); assert.equal(quest.hintsUsed,1);
      assert.equal(quest.submit(String(expected[r][i])).status,'correct'); assert.equal(quest.records.length,i+1);
      assert.equal(quest.submit(String(expected[r][i])).status,'inactive'); assert.equal(quest.records.length,i+1);
      quest.advance();
    }
    assert.equal(quest.phase,'complete'); assert.ok(quest.completed.has(r));
  }
  assert.equal(quest.completed.size,ROOMS.length);
  quest.reset();assert.equal(quest.phase,'home');assert.equal(quest.roomId,null);assert.equal(quest.completed.size,ROOMS.length);
});
test('answers require the rate rounded to one decimal, allowing equivalent trailing zeros', () => {
  const q=new QuestSession();q.choose(1);q.stepIndex=1;q.phase='mission';
  for (const input of ['33.33','33.34','33.4','33.299']) {
    q.choose(1);q.stepIndex=1;q.phase='mission';
    assert.equal(q.submit(input).status,'incorrect');
  }
  assert.equal(q.submit('33.3').status,'correct');
  const q2=new QuestSession();q2.choose(0);q2.phase='mission';
  assert.equal(q2.submit('20').status,'correct');
  q2.choose(0);q2.phase='mission';
  assert.equal(q2.submit('20.0').status,'correct');
  const q3=new QuestSession();q3.choose(1);q3.stepIndex=2;q3.phase='mission';
  assert.equal(q3.submit('16.6').status,'incorrect');
  assert.equal(q3.submit('16.70').status,'correct');
});
test('three wrong answers reveal a custom-concentration answer and allow every room to finish', () => {
  const mix=defaultDilutions();mix.norepi={amount:8,volume:100};
  const q=new QuestSession(mix);
  for (const room of ROOMS) {
    q.choose(room.id);
    for (const step of room.steps) {
      while(q.phase==='intro') q.advance();
      assert.equal(q.submit('').status,'invalid'); assert.equal(q.attempts,0);
      assert.equal(q.submit('999').status,'incorrect');
      assert.equal(q.submit('998').status,'incorrect');
      assert.notEqual(step.retry[0],step.retry[1]);
      assert.equal(q.records.length,q.stepIndex);
      assert.equal(q.submit('997').status,'review');
      assert.equal(q.phase,'review');
      const record=q.records.at(-1);
      assert.equal(record.outcome,'review'); assert.equal(record.attempts,3);
      assert.equal(record.submitted,997); assert.equal(record.answer,q.result.answer);
      if(room.id===0 && q.stepIndex===0) assert.equal(record.answer,7.5);
      assert.equal(q.submit(String(record.answer)).status,'inactive');
      assert.equal(q.records.length,q.stepIndex+1);
      q.advance();
      assert.equal(q.attempts,q.phase==='intro'?0:3);
    }
    assert.equal(q.phase,'complete');
    assert.ok(q.records.every(r=>r.outcome==='review'));
  }
  assert.equal(q.completed.size,ROOMS.length);
});
test('a correct third answer is a genuine success and review replay clears its attempts', () => {
  const q=new QuestSession();q.choose(0);q.phase='mission';
  q.submit('999');q.submit('998');
  assert.equal(q.submit('20').status,'correct');
  assert.equal(q.records[0].outcome,'correct');assert.equal(q.attempts,3);
  q.advance();assert.equal(q.stepIndex,1);assert.equal(q.attempts,0);
  q.phase='mission';q.submit('999');q.submit('998');q.submit('997');
  q.choose(0);assert.equal(q.phase,'intro');assert.equal(q.attempts,0);assert.equal(q.records.length,0);
});
test('replay clears per-room attempts and hints without losing completed-room collection', () => {
  const q=new QuestSession();q.completed.add(2);q.choose(0);q.phase='mission';q.hint();q.submit('5');q.choose(0);
  assert.equal(q.attempts,0);assert.equal(q.hintsUsed,0);assert.equal(q.records.length,0);assert.ok(q.completed.has(2));
  assert.throws(()=>q.choose(-1));assert.throws(()=>q.choose(ROOMS.length));assert.throws(()=>q.choose(1.5));
});

test('daily order, mass and potency stay distinct through the formula and hints', () => {
  const mix = defaultDilutions();
  const steroid = calculate(ROOMS[7], ROOMS[7].steps[0], mix);
  assert.equal(steroid.hourlyDose, 200 / 24);
  assert.match(steroid.formula, /200 ÷ 24/);
  assert.match(steroid.hints[1], /24로 나누/);
  const propofol = calculate(ROOMS[8], ROOMS[8].steps[1], mix);
  assert.equal(propofol.concentration, 20000);
  assert.match(propofol.explanation, /1 g = 1000000 mcg/);
  assert.equal(calculate(ROOMS[5], ROOMS[5].steps[1], mix).hourlyDose, 900);
  assert.throws(() => calculate(ROOMS[5], { drug: 'heparin', dose: 12, doseUnit: 'mg/kg/hr' }, mix), /역가/);
  assert.throws(() => calculate(ROOMS[5], { drug: 'heparin', dose: 12, doseUnit: 'units/kg/wk' }, mix), /지원하지 않는/);
});

test('separate propofol formulations keep independent custom labels, hints and rates', () => {
  const mix = defaultDilutions();
  mix.propofolB = { amount: 1.5, volume: 50 };
  const room = ROOMS[8];
  assert.equal(calculate(room, room.steps[0], mix).answer, 9);
  const changed = calculate(room, room.steps[1], validateDilutions(mix));
  assert.equal(changed.answer, 3);
  assert.match(changed.hints[2], /1500000 ÷ 50/);
  assert.equal(changed.mixLabel, '1.5 g / 최종 50 mL');
});

test('restored and newly entered settings must produce playable rounded answers', () => {
  const mix = defaultDilutions();
  mix.propofolB = { amount: 1000, volume: 1 };
  assert.throws(() => new QuestSession(mix), /Propofol/);
  mix.propofolB = { amount: 1e-15, volume: 1000000 };
  assert.throws(() => validateDilutions(mix), /Propofol/);
});
