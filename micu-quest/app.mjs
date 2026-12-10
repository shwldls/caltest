import { VERSION, DRUGS, ROOMS, QuestSession, defaultDilutions, validateDilutions, format, formatAnswer, parseAnswer } from './core.mjs?v=4.0.0';
import { GameAudio, DEFAULT_VOLUMES, normalizeVolumes } from './audio.mjs?v=3.8.0';

const $ = id => document.getElementById(id);
const game = $('game'), view = $('view');
// New defaults revision starts every browser with the exhibition owner's settings.
// Subsequent user edits persist within this revision; calculator storage is untouched.
const STORE = 'micu-quest:settings:v3.1';
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
let settings = { dilutions: defaultDilutions(), speed: 26, sound: false, bgm: true, voice: true, volumes: normalizeVolumes() };
try {
  const saved = JSON.parse(localStorage.getItem(STORE));
  if (saved) settings = { dilutions: validateDilutions({ ...defaultDilutions(), ...saved.dilutions }), speed: [0, 14, 26, 42].includes(saved.speed) ? saved.speed : 26, sound: saved.sound === true, bgm: saved.bgm !== false, voice: saved.voice !== false, volumes: normalizeVolumes(saved.volumes) };
} catch { /* Invalid/blocked storage falls back safely without touching calculator storage. */ }
if (!settings.bgm) settings.volumes.music = 0;
if (!settings.voice) settings.volumes.voice = 0;
let audioDraftVolumes = null;
function audioPreferences() {
  const volumes = audioDraftVolumes || settings.volumes;
  return { ...settings, volumes, bgm: volumes.music > 0, voice: volumes.voice > 0 };
}
const audio = new GameAudio();
audio.configure(audioPreferences());
const session = new QuestSession(settings.dilutions);
const completedRecords = new Map();
let typing = false, typeFrame = 0, fullText = '', typeGeneration = 0;
let transitioning = false, lastAdvance = 0, toastTimer = 0;
let reactionTimer = 0;
const escapeHTML = str => String(str).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const checkIcon = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 5 5L20 6"/></svg>';
const wardSize = 3; // The illustration has three selectable beds in each shift.
const shifts = Array.from({ length: Math.ceil(ROOMS.length / wardSize) }, (_, i) =>
  ROOMS.slice(i * wardSize, (i + 1) * wardSize));
const shiftTitles = ['첫 근무', '심뇌혈관', '지속주입', '이송·인계'];
const totalMissions = ROOMS.reduce((total, room) => total + room.steps.length, 0);
let selectedShift = 0;
const bedNo = n => String(n + 1).padStart(2, '0');
function art(kind, className = '', label = '') {
  const boxes = { doctor: '0 0 640 752', nurse: '640 0 626 752', 'map-doctor': '220 795 280 440', 'map-nurse': '780 800 300 435' };
  return `<svg class="pixel-art ${className}" viewBox="${boxes[kind]}" ${label ? `role="img" aria-label="${escapeHTML(label)}"` : 'aria-hidden="true"'}><image href="./assets/characters-v3.png" width="1266" height="1243"/></svg>`;
}
const cheers = {
  doctor: { name: '담당 의사', messages: ['선생님, 오늘도 혼자 고민하지 마세요. 우리 같이 확인하면 됩니다.', '계산이 바로 안 나와도 괜찮아요. 잠깐 멈추고 단위부터 차근차근 봅시다.', '한 번 더 확인하는 선생님 덕분에 든든합니다. 오늘도 함께 잘해봅시다.'] },
  nurse: { name: '동료 간호사', messages: ['선생님의 꼼꼼한 확인이 환자를 지켜요. 오늘 근무도 응원할게요!', '바쁜 근무 속에서도 애쓰는 거 알아요. 잠깐 어깨 펴고, 우리 같이 힘내요!', '처음부터 다 아는 사람은 없잖아요. 하나씩 익혀가는 선생님, 충분히 잘하고 있어요.'] },
};
const cheerCount = { doctor: 0, nurse: 0 };
let cheerActor = null, hoveredRoom = null, focusedRoom = null;
function updateActors(name) {
  const interactive = ['home', 'select'].includes(name);
  $('actors').setAttribute('aria-hidden', String(!interactive));
  $('actors').innerHTML = ['doctor','nurse'].map(kind => interactive
    ? `<button type="button" class="npc-button" data-npc="${kind}" aria-label="${kind === 'doctor' ? '의사' : '간호사'}에게 말 걸기" aria-controls="cheer-panel" aria-expanded="false">${art(`map-${kind}`, `map-${kind}`)}</button>`
    : art(`map-${kind}`, `map-${kind}`)).join('<span class="talk-bubble" aria-hidden="true">···</span>');
}
function closeCheer(restoreFocus = false) {
  $('cheer-panel').hidden = true;
  const button = $('actors').querySelector(`[data-npc="${cheerActor}"]`);
  button?.setAttribute('aria-expanded','false');
  if (restoreFocus) button?.focus({preventScroll:true});
  cheerActor = null;
}
function showCheer(kind) {
  if (transitioning || !['home','select'].includes(session.phase) || !cheers[kind]) return;
  closeCheer(); cheerActor = kind;
  const character = cheers[kind];
  $('cheer-speaker').textContent = character.name;
  $('cheer-message').textContent = character.messages[cheerCount[kind]++ % character.messages.length];
  $('cheer-panel').hidden = false;
  $('actors').querySelector(`[data-npc="${kind}"]`).setAttribute('aria-expanded','true');
  sound('success');
}
function updateRoomHighlight() {
  const room = session.phase === 'select' ? hoveredRoom ?? focusedRoom : null;
  if (room === null) delete game.dataset.highlightedRoom; else game.dataset.highlightedRoom = room;
  view.querySelectorAll('.bed-hotspot[data-room],.room-card[data-room]').forEach(element => {
    element.classList.toggle('is-room-highlighted', element.dataset.room === room);
  });
}
function saveSettings() {
  try { localStorage.setItem(STORE, JSON.stringify(settings)); return true; }
  catch { toast('현재 게임에 적용했어요. 이 브라우저에서는 설정을 저장할 수 없어요.'); return false; }
}
function toast(message) {
  clearTimeout(toastTimer); $('toast').textContent = message; $('toast').classList.add('show');
  toastTimer = setTimeout(() => $('toast').classList.remove('show'), 3600);
}
function sound(kind = 'click') {
  audio.configure(audioPreferences());
  return audio.play(kind);
}
// Recreate audio on the next gesture after a call, screen lock or app switch.
document.addEventListener('visibilitychange', () => { if (document.hidden) audio.release(); });
window.addEventListener('pagehide', () => audio.release());
function updateSoundButton() {
  if ($('settings-sound-toggle')) $('settings-sound-toggle').textContent = settings.sound ? '전체 소리 끄기' : '전체 소리 켜기';
  $('sound-toggle').setAttribute('aria-pressed', String(settings.sound));
  $('sound-toggle').setAttribute('aria-label', settings.sound ? '게임 소리 끄기' : '게임 소리 켜기');
  $('sound-toggle').innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9h4l5-4v14l-5-4H4z${settings.sound ? 'M17 8c3 2 3 6 0 8m3-11c5 4 5 10 0 14' : 'M17 9l4 6m0-6-4 6'}"/></svg><span class="sound-label">소리 ${settings.sound ? '켬' : '끔'}</span>`;
}
function stopTyping() {
  cancelAnimationFrame(typeFrame); typeGeneration++; typing = false; audio.stopVoices('voice');
}
function completeTyping() {
  if (!typing) return false;
  stopTyping(); const speech = $('speech'); if (speech) { speech.textContent = fullText; speech.classList.remove('typing'); }
  $('speech-announcement')?.replaceChildren(document.createTextNode(fullText));
  return true;
}
function startTyping(text) {
  stopTyping(); fullText = text;
  const speech = $('speech'); if (!speech) return;
  if (!settings.speed || reducedMotion.matches) { speech.textContent = text; $('speech-announcement').textContent = text; return; }
  typing = true; speech.textContent = ''; speech.classList.add('typing');
  const generation = typeGeneration, chars = Array.from(text); let start = 0, shown = 0;
  const tick = now => {
    if (generation !== typeGeneration || !speech.isConnected) return;
    if (!start) start = now;
    const count = Math.min(chars.length, Math.floor((now - start) / settings.speed) + 1);
    speech.textContent = chars.slice(0, count).join('');
    if (count > shown) audio.dialogue(chars.slice(shown, count).join(''));
    shown = count;
    if (count === chars.length) { typing = false; speech.classList.remove('typing'); $('speech-announcement').textContent = text; }
    else typeFrame = requestAnimationFrame(tick);
  };
  typeFrame = requestAnimationFrame(tick);
}
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
async function transition(change, label = '') {
  if (transitioning) return;
  transitioning = true; stopTyping(); game.setAttribute('aria-busy', 'true'); view.inert = true;
  $('transition-label').textContent = label;
  $('transition').classList.add('active');
  try {
    await wait(reducedMotion.matches ? 0 : 260);
    change(); render();
    await wait(reducedMotion.matches ? 0 : 100);
    $('transition').classList.remove('active');
    await wait(reducedMotion.matches ? 0 : 300);
  } finally {
    transitioning = false; game.removeAttribute('aria-busy'); view.inert = false;
    const focus = view.querySelector('[data-autofocus], h1, h2');
    if (focus) { if (!focus.hasAttribute('tabindex')) focus.tabIndex = -1; focus.focus({preventScroll:true}); }
  }
}
function setView(name) {
  closeCheer(); hoveredRoom = null; focusedRoom = null; delete game.dataset.highlightedRoom;
  game.dataset.view = name;
  updateActors(name);
  window.scrollTo(0, 0);
  if (session.roomId !== null) game.dataset.room = String(session.roomId % wardSize); else delete game.dataset.room;
  $('bed-marker').textContent = session.roomId === null ? '' : bedNo(session.roomId);
  $('shift-label').textContent = session.roomId === null ? '' : `사례 ${bedNo(session.roomId)} · 미션 ${session.stepIndex + 1}/${session.room.steps.length}`;
}
function homeView() {
  setView('home');
  view.innerHTML = `
    <div class="quest-cover entrance">
      <p class="cover-kicker"><span class="tiny-cross" aria-hidden="true"></span>중환자실 약물 계산</p>
      <h1>MICU <em>QUEST</em></h1>
      <p class="cover-description">환자의 인계를 듣고, 처방과 희석 농도로<br>펌프 주입 속도를 계산해 보세요.</p>
      <div class="cover-meta"><span>환자 사례 <b>${ROOMS.length}</b></span><span>계산 미션 <b>${totalMissions}</b></span></div>
      <button class="btn primary cover-start" data-action="start" data-autofocus type="button">사례 선택하기</button>
    </div>`;
}
function selectView() {
  setView('select');
  view.innerHTML = `
    <div class="roster-heading">
      <p class="cover-kicker">MICU QUEST</p>
      <h1 data-autofocus>환자 사례 선택</h1>
      <p>근무를 고르고, 인계받을 환자를 선택하세요.</p>
    </div>
    <div id="ward-targets" class="ward-targets" aria-label="선택한 근무의 병상"></div>
    <section class="roster-sheet" aria-label="환자 사례 목록">
      <div class="roster-tools">
        <div class="roster-status"><strong>근무별 사례</strong><span id="roster-progress">완료 ${session.completed.size} / ${ROOMS.length}</span></div>
        <div class="shift-switch" role="group" aria-label="사례 범위 선택">
          ${shifts.map((group, i) => {
            const range = `${bedNo(group[0].id)}–${bedNo(group.at(-1).id)}`;
            const title = shiftTitles[i] ?? `근무 ${i + 1}`;
            return `<button type="button" data-shift="${i}" aria-pressed="${i === selectedShift}" aria-label="${title}, 사례 ${range}" aria-controls="case-deck"><span>${range}</span> ${title}</button>`;
          }).join('')}
        </div>
      </div>
      <div id="case-deck" class="case-deck"></div>
      <div class="roster-bottom"><span id="shift-count" role="status"></span><button class="btn roster-random" type="button" data-action="random">${session.completed.size === ROOMS.length ? '무작위 사례' : '미완료 사례 무작위 배정'}</button></div>
    </section>`;
  updateShift();
}
function updateShift() {
  const rooms = shifts[selectedShift];
  // The numbered targets and cards always describe the same three patients.
  $('ward-targets').innerHTML = rooms.map(room => `
    <button class="bed-hotspot" type="button" data-room="${room.id}" aria-label="사례 ${bedNo(room.id)} ${room.title}">
      <span>${bedNo(room.id)}</span>
    </button>`).join('');
  $('case-deck').innerHTML = rooms.map(room => {
    const done = session.completed.has(room.id);
    return `<button class="case-card room-card ${room.color}" type="button" data-room="${room.id}">
      <span class="case-meta"><span>CASE <b>${bedNo(room.id)}</b></span><span class="case-state ${done ? 'is-done' : ''}">${done ? '✓ 완료' : `미션 ${room.steps.length}개`}</span></span>
      <strong class="case-title">${room.title}</strong>
      <span class="case-subtitle">${room.subtitle}</span>
      <span class="case-drugs">${room.summary}</span>
    </button>`;
  }).join('');
  for (const button of view.querySelectorAll('[data-shift]')) {
    button.setAttribute('aria-pressed', String(Number(button.dataset.shift) === selectedShift));
  }
  const completed = rooms.filter(room => session.completed.has(room.id)).length;
  $('shift-count').textContent = `사례 ${bedNo(rooms[0].id)}–${bedNo(rooms.at(-1).id)} · 이 근무에서 ${completed}/${rooms.length} 완료`;
  hoveredRoom = null;
  focusedRoom = null;
  updateRoomHighlight();
}
function chapter() {
  const room = session.room;
  return `<div class="chapter-tag entrance"><span class="chapter-number">${bedNo(room.id)}</span><div><span class="eyebrow">${room.badge} / MISSION ${session.stepIndex + 1}</span><h2>${room.title}</h2></div><div class="mission-dots" aria-label="${room.steps.length}개 중 ${session.stepIndex + 1}번째 미션">${room.steps.map((_, i) => `<i class="${i < session.stepIndex ? 'done' : i === session.stepIndex ? 'current' : ''}"></i>`).join('')}</div></div><div class="vital-chip"><div class="vital-wave" aria-hidden="true"><svg viewBox="0 0 100 25"><path d="M0 15h20l5-5 5 10 8-18 8 23 7-10h47"/></svg></div><span>${room.vitals[0]} <b>${room.vitals[1]}</b> <small>${room.vitals[2]}</small></span></div>`;
}
function conversationView(state = 'intro') {
  setView(state);
  const { room, step } = session, result = session.result;
  const correct = state === 'correct', review = state === 'review', answered = correct || review;
  const record = review ? session.records.at(-1) : null;
  view.innerHTML = `${chapter()}<div class="story-panel entrance ${correct ? 'celebrate' : ''}"><div class="portrait">${art('doctor', 'portrait-art', '담당 의사 픽셀 초상화')}<div class="nameplate"><span class="live-dot"></span><b>담당 의사</b><small>중환자의학과</small></div></div><div class="dialog-box"><div class="dialog-heading"><span class="eyebrow">${review ? '오답 · 정답과 풀이 확인' : correct ? 'MISSION CLEAR' : '담당 의사 · 처방 확인'}</span><span class="dialog-count">${review ? '오답 3회' : correct ? '확인했습니다.' : `${session.lineIndex + 1} / ${step.lines.length}`}</span></div>${review ? `<p class="review-submitted">입력한 답: ${format(record.submitted)} mL/hr · 오답</p>` : ''}${answered ? `<div class="success-answer ${review ? 'review-answer' : ''}">${correct ? checkIcon : '<span class="review-label">정답</span>'}<b>${formatAnswer(result.answer)}</b><span>mL/hr</span></div>` : ''}<p class="speech" id="speech" aria-hidden="true"></p><p class="sr-only" id="speech-announcement" aria-live="polite"></p>${answered ? `<details class="solution" ${review ? 'open' : ''}><summary>계산 풀이 확인</summary><p>${result.formula} = <b>${formatAnswer(result.answer)} mL/hr</b></p><p>${result.explanation}</p></details>` : ''}<div class="dialog-footer"><span>${answered ? '' : '타이핑 중 누르면 대사가 한 번에 표시돼요.'}</span><button class="btn ${answered ? 'primary' : 'dark'} next-btn" data-action="next" type="button" data-autofocus>${answered ? session.stepIndex + 1 === room.steps.length ? '병실 미션 완료' : '다음 처방으로' : '▼ 다음'}</button></div></div></div>${correct ? '<div class="confetti" aria-hidden="true">' + Array.from({length:16}, (_,i) => `<i style="--i:${i}"></i>`).join('') + '</div>' : ''}`;
  startTyping(review ? `선생님, 이번에는 풀이를 함께 확인해 보죠. 정답은 ${formatAnswer(result.answer)} mL/hr입니다. 확인하고 다음으로 넘어가겠습니다.` : correct ? step.success : step.lines[session.lineIndex]);
}
function missionView() {
  setView('mission');
  const { room, step } = session, result = session.result;
  view.innerHTML = `${chapter()}<div class="mission-layout entrance"><section class="order-card panel"><div class="mini-guide">${art('doctor', '', '담당 의사')}<div><span class="eyebrow">처방 확인</span><p>펌프 주입 속도 계산</p></div><span class="step-chip">${session.stepIndex + 1} / ${room.steps.length}</span></div><h2 class="drug-title">${DRUGS[step.drug].name}<small>${step.label}</small></h2><dl class="prescription"><div><dt>환자</dt><dd>${room.patient}</dd></div><div><dt>체중</dt><dd>${room.weight} <span>kg</span></dd></div><div class="rx-dose"><dt>처방 용량</dt><dd>${format(step.dose)} <span>${step.doseUnit}</span></dd></div><div><dt>희석액</dt><dd>${result.mixLabel}</dd></div></dl><p class="clinical-note">${step.note}</p><div class="example-note"><span class="tiny-cross"></span><div><b>교육용 예시 농도</b><span>이 사례에 설정한 농도입니다. 실제 투약에 사용하지 마세요.</span></div></div><div class="hint-row"><button class="text-btn" type="button" data-action="hint">계산 힌트 <span aria-hidden="true">+</span></button><span id="hint-count">0 / 3</span></div><div id="hint-text" class="hint-text" aria-live="polite" hidden></div></section><form class="calc-card panel" id="answer-form" novalidate><div class="calc-heading"><label for="answer-value">펌프 주입 속도</label><button class="text-btn" data-action="clear" type="button">지우기</button></div><div class="answer-field"><input id="answer-value" name="answer" type="text" inputmode="decimal" autocomplete="off" autocapitalize="off" spellcheck="false" enterkeyhint="done" maxlength="16" placeholder="0.0" aria-describedby="rounding-note answer-feedback" aria-label="주입 속도 mL/hr"><span>mL/hr</span></div><p id="rounding-note" class="rounding-note">소수 첫째 자리까지 반올림해 주세요. 끝자리 0은 생략할 수 있어요.</p><div class="keypad" aria-label="숫자 키패드">${['7','8','9','4','5','6','1','2','3','.','0','backspace'].map(key => `<button type="button" data-key="${key}" aria-label="${key === 'backspace' ? '한 자리 지우기' : key === '.' ? '소수점' : key}">${key === 'backspace' ? '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5h12v14H9l-7-7zM12 9l5 6m0-6-5 6"/></svg>' : key}</button>`).join('')}</div><div id="answer-feedback" class="answer-feedback" role="status" aria-live="polite">숫자를 입력하고 제출해 주세요. 세 번 틀리면 풀이와 함께 진행해요.</div><button class="btn primary submit-btn" type="submit">정답 제출 <span aria-hidden="true">→</span></button></form></div><div id="wrong-reaction" class="wrong-reaction" role="status" hidden>${art('doctor')}<p>선생님, 주입 속도 다시 확인해 주세요.<br>처방 단위와 희석 농도부터 같이 보죠.</p></div>`;
  const input = $('answer-value');
  // Custom keypad avoids iOS keyboard covering the game; physical typing remains available.
  if (matchMedia('(pointer: coarse)').matches) { input.inputMode = 'none'; input.readOnly = true; }
}
function completeView(all = false) {
  setView(all ? 'allcomplete' : 'complete');
  const room = session.room;
  const records = all ? [...completedRecords.values()].flat() : session.records;
  view.innerHTML = `<section class="completion-panel entrance"><div class="complete-portrait">${art('nurse', '', '담당 간호사 픽셀 초상화')}</div><div class="completion-content"><span class="eyebrow">${all ? 'ALL MISSIONS COMPLETE' : `ROOM ${bedNo(room.id)} / COMPLETE`}</span><div class="clear-stamp">${checkIcon}<span>SHIFT<br>CLEAR</span></div><h1>${all ? '오늘의 근무, 무사히 완료!' : '이 병실의 미션을 마쳤어요.'}</h1><p class="completion-message">${all ? `환자 사례 ${ROOMS.length}개와 계산 미션 ${totalMissions}개를 모두 마쳤어요.` : room.title}</p><div class="completion-stats"><span><b>${records.length}</b>완료 미션</span><span><b>${records.filter(r=>r.attempts===1).length}</b>첫 시도 성공</span><span><b>${session.completed.size}<small>/ ${ROOMS.length}</small></b>완료 병실</span></div><details class="record-details"><summary>나의 계산 기록</summary><ul>${records.map(r=>`<li><span>${DRUGS[r.drug].name}<small>${r.label} · ${r.outcome === 'review' ? '오답 후 풀이 확인' : '정답'}</small></span><b>${formatAnswer(r.answer)} <small>mL/hr</small></b></li>`).join('')}</ul></details><div class="completion-actions">${all ? '<button type="button" class="btn primary" data-action="new-player" data-autofocus>다음 참가자 시작 →</button><button type="button" class="btn secondary" data-action="select">병실 다시 둘러보기</button>' : `<button type="button" class="btn primary" data-action="${session.completed.size === ROOMS.length ? 'allcomplete' : 'select'}" data-autofocus>${session.completed.size === ROOMS.length ? '전체 미션 결과 보기' : '다음 환자 선택'} →</button><button type="button" class="btn secondary" data-action="next-visitor">다음 참가자 시작</button><button type="button" class="btn secondary" data-action="replay">이 병실 다시 도전</button>`}</div><p class="completion-note">교육용 예시 농도 기준 · 실제 처방 판단을 평가하는 게임이 아닙니다.</p></div></section>`;
}
function render() {
  stopTyping(); clearTimeout(reactionTimer);
  ({ home: homeView, select: selectView, intro: () => conversationView(), mission: missionView, correct: () => conversationView('correct'), review: () => conversationView('review'), complete: () => completeView(), allcomplete: () => completeView(true) }[session.phase] || homeView)();
}
function chooseRoom(id) { selectedShift = Math.floor(id / wardSize); sound(); transition(() => session.choose(id), `${bedNo(id)}호실 · ${ROOMS[id].title}`); }
function next() {
  if (transitioning || !['intro','correct','review'].includes(session.phase)) return;
  // The first click completes typing; only a subsequent click can advance the story.
  if (completeTyping()) { sound(); lastAdvance = performance.now(); return; }
  if (performance.now() - lastAdvance < 180) return;
  lastAdvance = performance.now(); sound();
  const before = session.phase, index = session.stepIndex;
  session.advance();
  if (session.phase === 'complete') completedRecords.set(session.roomId, session.records.map(r => ({...r})));
  if (before !== session.phase || index !== session.stepIndex) transition(() => {}, session.phase === 'mission' ? 'CALCULATION MISSION' : session.phase === 'complete' ? 'ROOM CLEAR' : '새로운 처방');
  else { const speech = $('speech'); $('speech-announcement').textContent = ''; $('view').querySelector('.dialog-count').textContent = `${session.lineIndex + 1} / ${session.step.lines.length}`; if (speech) startTyping(session.step.lines[session.lineIndex]); }
}
function submitAnswer() {
  if (transitioning || session.phase !== 'mission') return;
  const input = $('answer-value'), feedback = $('answer-feedback');
  const result = session.submit(input.value);
  if (result.status === 'invalid') { feedback.textContent = '0보다 큰 숫자를 입력해 주세요.'; feedback.dataset.state = 'error'; input.setAttribute('aria-invalid','true'); sound('wrong'); return; }
  if (result.status === 'incorrect') {
    const message = session.step.retry[session.attempts - 1];
    feedback.textContent = `${session.attempts} / 3회 오답 · ${message}`; feedback.dataset.state = 'error'; input.setAttribute('aria-invalid','true');
    const card = $('answer-form'); card.classList.remove('shake'); void card.offsetWidth; card.classList.add('shake');
    $('wrong-reaction').querySelector('p').textContent = message;
    $('wrong-reaction').hidden = false; clearTimeout(reactionTimer); reactionTimer = setTimeout(() => { const reaction = $('wrong-reaction'); if (reaction) reaction.hidden = true; }, 6000);
    sound('wrong'); return;
  }
  if (result.status === 'review') { input.blur(); sound('wrong'); transition(() => {}, '오답 · 정답과 풀이 확인'); return; }
  if (result.status === 'correct') { input.blur(); sound('success'); transition(() => {}, 'MISSION CLEAR'); }
}
function keyInput(key) {
  if (transitioning || session.phase !== 'mission') return;
  const input = $('answer-value'); let value = input.value;
  if (key === 'backspace') value = value.slice(0,-1);
  else if (key === '.') { if (value.includes('.')) return; value = value ? value + '.' : '0.'; }
  else if (/^\d$/.test(key)) { if (value.length >= 16) return; value = value === '0' ? key : value + key; }
  input.value = value; input.removeAttribute('aria-invalid'); sound();
}
function showSettings() {
  completeTyping();
  const active = ['intro','mission','correct','review'].includes(session.phase);
  const dialog = $('settings-dialog');
  audioDraftVolumes = { ...settings.volumes };
  dialog.innerHTML = `<form id="settings-form" novalidate><div class="modal-heading"><button class="modal-close icon-btn" type="button" data-action="close-settings" aria-label="설정 닫기">×</button><span class="eyebrow">GAME SETTINGS / v${VERSION}</span><h2 id="settings-title">나의 근무 설정</h2><p>모든 농도는 <b>교육용 예시</b>입니다. 계산에는 약물이 포함된 최종 혼합액의 부피를 사용합니다.</p></div><div class="preference-row"><label for="type-speed">대사 표시 속도</label><select id="type-speed" name="speed"><option value="42">천천히</option><option value="26">보통</option><option value="14">빠르게</option><option value="0">즉시 표시</option></select></div><section class="sound-settings" aria-labelledby="sound-settings-title"><div class="sound-settings-heading"><h3 id="sound-settings-title">소리별 음량</h3><button class="text-btn" type="button" data-action="sound" id="settings-sound-toggle">${settings.sound ? '전체 소리 끄기' : '전체 소리 켜기'}</button></div>${Object.entries({music:'배경음',voice:'대사 타이핑 소리',click:'버튼 효과음',success:'정답 효과음',wrong:'오답 효과음'}).map(([key,label])=>`<div class="volume-row"><div class="volume-heading"><label for="volume-${key}">${label}</label><output id="volume-${key}-output" for="volume-${key}">${audioDraftVolumes[key]}%</output></div><div class="volume-controls"><input id="volume-${key}" name="volume-${key}" type="range" min="0" max="100" step="1" value="${audioDraftVolumes[key]}" data-volume="${key}" aria-label="${label} 음량" aria-valuetext="${audioDraftVolumes[key]}%"><button class="text-btn" type="button" data-action="preview-${key}" aria-label="${label} 미리 듣기">듣기</button></div></div>`).join('')}<p class="settings-footnote">0%는 해당 소리 끄기 · 100%까지 키울 수 있어요.<br>조절하면 바로 반영됩니다. 설정 저장을 누르면 다음에도 유지돼요.</p><p id="sound-preview-status" class="sound-preview-status" role="status" aria-live="polite"></p></section><div class="mix-heading"><h3>교육용 희석 농도</h3><button type="button" class="text-btn" data-action="default-mixes" ${active ? 'disabled' : ''}>예시값으로 복원</button></div>${active ? '<p class="settings-lock">진행 중에는 농도를 바꿀 수 없어요. 병실 미션을 마치거나 시작 화면으로 돌아가면 변경할 수 있어요.</p>' : ''}<div class="mix-table"><div class="mix-table-head"><span>약물명</span><span>약물량</span><span>최종 부피</span></div>${Object.entries(DRUGS).map(([key,d])=>`<div class="mix-row"><label for="mix-${key}-amount">${d.name}</label><div><input id="mix-${key}-amount" name="${key}-amount" type="text" inputmode="decimal" value="${format(settings.dilutions[key].amount)}" aria-label="${d.name} 약물량 ${d.unit}" ${active ? 'disabled' : ''}><span>${d.unit}</span></div><div><input id="mix-${key}-volume" name="${key}-volume" type="text" inputmode="decimal" value="${format(settings.dilutions[key].volume)}" aria-label="${d.name} 최종 부피 mL" ${active ? 'disabled' : ''}><span>mL</span></div></div>`).join('')}</div><p id="settings-error" class="settings-error" role="alert"></p><p class="settings-footnote">이 브라우저에만 저장됩니다. 농도를 변경하면 문제·정답·힌트가 함께 바뀝니다.<br>각 숫자는 유효숫자 12자리까지 입력할 수 있습니다. 실제 환자 처방이나 개인정보를 입력하지 마세요.</p><div class="modal-actions"><button class="btn secondary" type="button" data-action="close-settings">취소</button><button class="btn primary" type="submit">설정 저장</button></div></form>`;
  $('type-speed').value = String(settings.speed);
  dialog.showModal();
}
function submitSettings() {
  const form = $('settings-form'), active = ['intro','mission','correct','review'].includes(session.phase);
  try {
    const dilutions = active ? settings.dilutions : Object.fromEntries(Object.keys(DRUGS).map(key => [key, { amount: parseAnswer(form.elements[`${key}-amount`].value), volume: parseAnswer(form.elements[`${key}-volume`].value) }]));
    const validated = validateDilutions(dilutions);
    settings.dilutions = validated; settings.speed = Number(form.elements.speed.value);
    settings.volumes = normalizeVolumes(audioDraftVolumes); audioDraftVolumes = null;
    settings.bgm = settings.volumes.music > 0; settings.voice = settings.volumes.voice > 0;
    audio.configure(audioPreferences());
    session.dilutions = validateDilutions(validated);
    const saved = saveSettings(); $('settings-dialog').close(); if (saved) toast('설정을 저장했어요. 음량은 바로 적용됩니다.');
  } catch (error) { $('settings-error').textContent = error.message; }
}
async function handleAction(action) {
  if (transitioning) return;
  if (action === 'next') { next(); return; }
  if (action === 'close-cheer') { closeCheer(true); sound(); return; }
  if (action.startsWith('preview-')) {
    if (!settings.sound) { $('sound-preview-status').textContent = '위쪽의 전체 소리 켜기를 눌러 주세요.'; return; }
    $('sound-preview-status').textContent = '';
    sound(action.slice(8)); return;
  }
  if (action === 'sound') {
    settings.sound = !settings.sound; audio.configure(audioPreferences()); updateSoundButton(); saveSettings();
    if (settings.sound) {
      const played = await sound('success');
      if (!settings.sound) return;
      if (played) toast('소리를 켰어요. 배경음·대사음은 설정에서 조절할 수 있어요.');
      else { settings.sound = false; audio.configure(audioPreferences()); updateSoundButton(); saveSettings(); toast('소리를 시작하지 못했어요. 소리 버튼을 다시 눌러 주세요.'); }
    } else toast('모든 게임 소리를 껐어요.');
    return;
  }
  sound();
  switch(action) {
    case 'start': case 'select': transition(() => { session.phase = 'select'; session.roomId = null; }, 'PATIENT SELECT'); break;
    case 'random': {
      const unfinished = ROOMS.filter(room => !session.completed.has(room.id));
      const pool = unfinished.length ? unfinished : ROOMS;
      chooseRoom(pool[Math.floor(Math.random() * pool.length)].id);
      break;
    }
    case 'hint': { const hint = session.hint(); if (hint) { $('hint-text').hidden = false; $('hint-text').textContent = hint; $('hint-count').textContent = `${Math.min(session.hintsUsed,3)} / 3`; } break; }
    case 'clear': $('answer-value').value = ''; $('answer-value').removeAttribute('aria-invalid'); break;
    case 'settings': showSettings(); break;
    case 'close-settings': audioDraftVolumes = null; audio.configure(audioPreferences()); $('settings-dialog').close(); break;
    case 'default-mixes': { if (['intro','mission','correct','review'].includes(session.phase)) break; const defaults = defaultDilutions(); for (const [key,value] of Object.entries(defaults)) { $(`mix-${key}-amount`).value = value.amount; $(`mix-${key}-volume`).value = value.volume; } break; }
    case 'home': if (['intro','mission','correct','review'].includes(session.phase)) { completeTyping(); $('leave-dialog').showModal(); } else transition(()=>session.reset(),'MICU QUEST'); break;
    case 'cancel-leave': $('leave-dialog').close(); break;
    case 'confirm-leave': $('leave-dialog').close(); transition(()=>session.reset(),'MICU QUEST'); break;
    case 'replay': chooseRoom(session.roomId); break;
    case 'allcomplete': transition(()=>{session.phase='allcomplete';},'ALL MISSIONS COMPLETE'); break;
    case 'next-visitor': transition(()=>{session.completed.clear(); completedRecords.clear(); selectedShift = 0; session.reset(); session.phase='select';},'다음 참가자의 환자를 선택해 주세요'); break;
    case 'new-player': transition(()=>{session.completed.clear(); completedRecords.clear(); selectedShift = 0; session.reset();},'새로운 근무를 시작합니다'); break;
  }
}
document.addEventListener('click', event => {
  const shift = event.target.closest('[data-shift]');
  if (shift && !transitioning && session.phase === 'select') {
    selectedShift = Number(shift.dataset.shift);
    updateShift();
    sound();
    return;
  }
  const npc = event.target.closest('[data-npc]');
  if (npc) { showCheer(npc.dataset.npc); return; }
  const action = event.target.closest('[data-action]');
  if (action) { handleAction(action.dataset.action); return; }
  const room = event.target.closest('button[data-room]'); if (room && session.phase === 'select') { chooseRoom(Number(room.dataset.room)); return; }
  const key = event.target.closest('[data-key]'); if (key) keyInput(key.dataset.key);
});
const roomControl = target => target instanceof Element ? target.closest('.bed-hotspot[data-room],.room-card[data-room]') : null;
view.addEventListener('pointerover', event => {
  if (event.pointerType === 'touch') return;
  const control = roomControl(event.target);
  if (control) { hoveredRoom = control.dataset.room; updateRoomHighlight(); }
});
view.addEventListener('pointerout', event => {
  if (event.pointerType === 'touch' || !roomControl(event.target)) return;
  hoveredRoom = roomControl(event.relatedTarget)?.dataset.room ?? null;
  updateRoomHighlight();
});
view.addEventListener('focusin', event => {
  focusedRoom = roomControl(event.target)?.dataset.room ?? null;
  hoveredRoom = null; updateRoomHighlight();
});
view.addEventListener('focusout', event => {
  focusedRoom = roomControl(event.relatedTarget)?.dataset.room ?? null;
  updateRoomHighlight();
});
document.addEventListener('input', event => {
  const key = event.target.dataset.volume;
  if (!audioDraftVolumes || !Object.hasOwn(DEFAULT_VOLUMES, key)) return;
  audioDraftVolumes[key] = Number(event.target.value);
  $(`volume-${key}-output`).textContent = `${audioDraftVolumes[key]}%`;
  event.target.setAttribute('aria-valuetext', `${audioDraftVolumes[key]}%`);
  audio.configure(audioPreferences());
});
$('settings-dialog').addEventListener('cancel', () => {
  audioDraftVolumes = null; audio.configure(audioPreferences());
});
document.addEventListener('submit', event => { if (event.target.id === 'answer-form') { event.preventDefault(); submitAnswer(); } else if (event.target.id === 'settings-form') { event.preventDefault(); submitSettings(); } });
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !$('cheer-panel').hidden && !$('settings-dialog').open) { event.preventDefault(); closeCheer(true); return; }
  if (event.repeat || event.isComposing || $('settings-dialog').open || $('leave-dialog').open || transitioning) return;
  const editing = /INPUT|TEXTAREA|SELECT/.test(event.target.tagName);
  if (['intro','correct','review'].includes(session.phase) && ['Enter',' '].includes(event.key) && !editing && !event.target.closest('summary') && (!event.target.closest('button') || event.target.closest('[data-action="next"]'))) { event.preventDefault(); next(); }
  else if (session.phase === 'mission' && (!editing || event.target.readOnly)) {
    if (/^\d$/.test(event.key) || event.key === '.') { event.preventDefault(); keyInput(event.key); }
    else if (event.key === 'Backspace') { event.preventDefault(); keyInput('backspace'); }
    else if (event.key === 'Enter' && !event.target.closest('button')) { event.preventDefault(); submitAnswer(); }
  }
});
// iOS dialogs can change viewport sizes; dvh and safe-area CSS handle the visible game.
updateSoundButton(); render();
