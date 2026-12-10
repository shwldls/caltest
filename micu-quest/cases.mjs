// Fictional adult ICU encounters. The order is given; the learner calculates a pump rate.
// Each drug key refers to an editable final mixture in core.mjs. Keep dialogue independent
// of default concentrations so it also reads correctly with a learner's saved mixtures.
export const additionalRooms = [
  {
    id: 3, title: '뇌출혈 환자의 CT 이송', subtitle: '출발 전과 복귀 후의 처방을 구분하기',
    patient: '64세 여자 · 뇌내출혈', weight: 66, badge: 'NEURO', color: 'mint',
    vitals: ['검사', 'CT', '이송 전'], summary: 'Nicardipine',
    steps: [
      {
        drug: 'nicardipine', label: '이송 펌프 준비', dose: 5, doseUnit: 'mg/hr',
        note: '출발 전 확인한 현재 처방 · 체중과 무관한 시간당 용량',
        lines: ['추적 뇌 CT를 갈 시간이에요. 병실 펌프에서 이송용 펌프로 바꾸기 전에 약 라벨을 같이 볼까요?',
          '현재 Nicardipine 처방은 5 mg/hr입니다. 준비된 혼합액으로 이송용 펌프에 입력할 속도를 알려 주세요.'],
        retry: ['처방에는 kg이 없어요. 66 kg은 이번 계산에 넣지 않습니다.', '시간당 5 mg을 약 라벨의 mg/mL로 나누어 보세요.'],
        success: '이송 펌프의 설정과 현재 처방을 대조했어요. 검사실 간호사에게도 같은 단위로 인계할게요.',
      },
      {
        drug: 'nicardipine', label: '검사 후 처방 변경', dose: 2.5, doseUnit: 'mg/hr',
        note: '복귀 후 재평가를 거친 새 처방 · 같은 혼합액 사용',
        lines: ['병실로 복귀했어요. 출발 전에 적어 둔 속도가 이송지에 남아 있네요.',
          '재평가 후 확인된 새 처방은 Nicardipine 2.5 mg/hr입니다. 지금 걸린 백은 그대로예요. 병실 펌프의 새 속도를 확인해 주세요.'],
        retry: ['이송 전 처방 대신 복귀 후 서명된 처방의 숫자를 읽어 보세요.', '혼합액은 그대로예요. 2.5 mg/hr를 현재 농도로 나눕니다.'],
        success: '계산한 속도와 변경 시각을 함께 인계하면 다음 근무자가 이송지의 예전 속도와 구분할 수 있어요.',
      },
    ],
  },
  {
    id: 4, title: '심부전 환자의 교대 인계', subtitle: '처방에 지정된 체중으로 계산하기',
    patient: '71세 남자 · 급성 심부전', weight: 70, badge: 'CARDIAC', color: 'peach',
    vitals: ['체중', '70', 'kg · 처방 기준'], summary: 'Dobutamine',
    steps: [
      {
        drug: 'dobutamine', label: '지속주입 인수', dose: 5, doseUnit: 'mcg/kg/min',
        note: '처방에 명시된 투여 기준 체중 70 kg',
        lines: ['야간 근무를 인계받는데 어제 체중과 오늘 측정값이 달라요. Dobutamine 처방에 사용할 체중을 다시 확인했습니다.',
          '이번 처방은 기준 체중 70 kg에 5 mcg/kg/min입니다. 약 라벨을 보고 현재 펌프가 몇 mL/hr여야 하는지 검산해 주세요.'],
        retry: ['이번 처방의 기준 체중은 70 kg입니다. 먼저 분당 몇 mcg인지 구해 보세요.', '시간당 mcg와 라벨의 mcg/mL를 같은 단위로 맞춰 주세요.'],
        success: '계산에 쓴 체중까지 함께 읽어 주셨네요. 다음 근무자도 같은 기준으로 검산할 수 있어요.',
      },
    ],
  },
  {
    id: 5, title: '관상동맥 집중관찰', subtitle: '두 펌프의 처방 단위를 구분하기',
    patient: '62세 남자 · 급성관상동맥증후군', weight: 75, badge: 'CORONARY', color: 'lilac',
    vitals: ['체중', '75', 'kg'], summary: 'Nitroglycerin · Heparin',
    steps: [
      {
        drug: 'nitro', label: '첫 번째 펌프', dose: 20, doseUnit: 'mcg/min',
        note: '지속주입 처방 · mcg/min',
        lines: ['관상동맥조영술을 기다리는 환자예요. 두 대의 펌프를 인계받았습니다. 첫 번째 라인부터 약 라벨과 대조해 볼까요?',
          '첫 번째는 Nitroglycerin 20 mcg/min입니다. 백에는 약물량이 mg로 적혀 있어요. 이 라인의 시간당 주입 속도를 계산해 주세요.'],
        retry: ['20 mcg/min에는 체중 단위가 없습니다. 1시간에 몇 mcg인가요?', '백의 mg를 mcg로 바꾼 다음 최종 부피로 나눠 보세요.'],
        success: '첫 번째 펌프를 확인했어요. 이제 줄을 따라가서 두 번째 펌프의 백과 처방을 맞춰 볼게요.',
      },
      {
        drug: 'heparin', label: '항응고제 펌프', dose: 12, doseUnit: 'units/kg/hr',
        note: '미분획 헤파린 지속주입 · 처방 기준 체중 75 kg',
        lines: ['두 번째는 미분획 Heparin입니다. 앞 펌프와 달리 처방 단위가 units/kg/hr예요.',
          '확인한 유지 처방은 12 units/kg/hr, 기준 체중은 75 kg입니다. 이 백의 농도로 유지 속도를 계산해 주세요.'],
        retry: ['체중 75 kg을 곱하면 시간당 몇 units인지 나옵니다.', '분당 처방이 아니므로 60을 곱하지 않아요. 시간당 units를 units/mL로 나누세요.'],
        success: '두 펌프를 구분했어요. 인계에는 각 약의 처방 단위와 계산한 펌프 속도를 함께 남깁니다.',
      },
    ],
  },
  {
    id: 6, title: '내시경실에서 온 환자', subtitle: '이미 끝난 부하 투여와 유지주입 구분하기',
    patient: '69세 여자 · 출혈성 소화성 궤양', weight: 58, badge: 'GI BLEED', color: 'mint',
    vitals: ['인계', '지혈 후', '회복 관찰'], summary: 'Pantoprazole',
    steps: [
      {
        drug: 'pantoprazole', label: '지혈 후 유지 처방', dose: 8, doseUnit: 'mg/hr',
        note: '부하 투여 완료 시각 확인 · 이어지는 지속주입만 계산',
        lines: ['재출혈 고위험 궤양으로 내시경 지혈술을 마치고 올라온 환자입니다. 인계지에는 Pantoprazole 부하 투여와 유지 처방이 나란히 있어요.',
          '부하 투여는 내시경실에서 완료된 것을 확인했어요. 지금 계산할 처방은 8 mg/hr 지속주입입니다. 준비된 백으로 속도를 확인해 주세요.'],
        retry: ['이미 투여한 부하량을 유지 용량에 더하지 않아요. 현재 처방의 단위를 확인해 보세요.', '시간당 8 mg을 백의 mg/mL로 나누면 됩니다.'],
        success: '부하 투여 완료 시각과 유지주입 시작 시각을 구분해 인계할 수 있겠어요.',
      },
    ],
  },
  {
    id: 7, title: '24시간 지속주입 처방', subtitle: '하루 총량을 시간당 속도로 바꾸기',
    patient: '74세 남자 · 패혈성 쇼크', weight: 72, badge: '24 HOURS', color: 'peach',
    vitals: ['기간', '24', '시간'], summary: 'Hydrocortisone',
    steps: [
      {
        drug: 'hydrocortisone', label: '일일 총량 처방', dose: 200, doseUnit: 'mg/day',
        note: '24시간에 걸친 연속 투여 · 일일 총량으로 발행된 처방',
        lines: ['승압제를 투여 중인 환자의 전자처방을 같이 읽어 볼까요? Hydrocortisone의 시간 단위가 다른 펌프들과 달라요.',
          '처방은 하루 총 200 mg을 24시간 동안 연속 투여하는 내용입니다. 약 라벨을 확인하고 시간당 몇 mL인지 계산해 주세요.'],
        retry: ['200 mg은 한 시간 용량이 아니라 24시간 총량이에요. 먼저 24로 나눠 보세요.', '계산 중간에는 반올림하지 말고, 최종 mL/hr에서 소수 첫째 자리로 반올림합니다.'],
        success: '하루 총량과 펌프의 시간당 유량을 각각 확인했어요. 다음 백의 준비 시간을 확인할 때도 이 차이가 중요해요.',
      },
    ],
  },
  {
    id: 8, title: '진정제 제형 교체', subtitle: '같은 처방을 서로 다른 두 라벨로 검산하기',
    patient: '56세 여자 · 폐렴 · 기계환기', weight: 60, badge: 'SEDATION', color: 'lilac',
    vitals: ['체중', '60', 'kg · 기계환기'], summary: 'Propofol 제형 A · B',
    steps: [
      {
        drug: 'propofolA', label: '교체 전 제형 A', dose: 25, doseUnit: 'mcg/kg/min',
        note: '제형 A 라벨 기준 · 처방 기준 체중 60 kg',
        lines: ['기계환기 중인 환자의 진정제 교체 시간이 다가왔어요. 현재 주입 중인 제형과 새로 받은 제형의 라벨을 따로 확인합시다.',
          '현재 처방은 Propofol 25 mcg/kg/min, 체중은 60 kg이에요. 먼저 제형 A 라벨로 교체 전 속도를 검산해 주세요.'],
        retry: ['분당 용량에는 체중 60 kg이 들어갑니다.', '제형 A의 라벨에서 1 mL에 몇 mcg가 들어 있는지 구해 보세요.'],
        success: '교체 전 속도를 확인했어요. 이제 새 제형에 적힌 총 약물량과 최종 부피를 다시 읽어 봅시다.',
      },
      {
        drug: 'propofolB', label: '교체 후 제형 B', dose: 25, doseUnit: 'mcg/kg/min',
        note: '처방 용량과 기준 체중은 동일 · 새 제형 B의 라벨 사용',
        lines: ['교체할 Propofol 제형 B에는 총 약물량이 g 단위로 적혀 있어요. 기존 펌프의 숫자를 그대로 옮기기 전에 계산해 봅시다.',
          '확인된 처방은 그대로 25 mcg/kg/min, 체중은 60 kg입니다. 제형 B의 라벨을 기준으로 교체 후 속도를 구해 주세요.'],
        retry: ['1 g은 1,000 mg이고 1 mg은 1,000 mcg입니다.', '시간당 필요한 mcg는 앞 단계와 같아요. 이번 백의 mcg/mL로 나누어 보세요.'],
        success: '두 제형의 라벨로 각각 계산했어요. 다음 근무자가 확인할 수 있게 제형 교체 시각과 새 속도를 함께 남길게요.',
      },
    ],
  },
  {
    id: 9, title: '서맥 환자의 시술실 이송', subtitle: '이송 전 인계서와 주입 펌프 대조하기',
    patient: '78세 여자 · 증상성 서맥', weight: 60, badge: 'TRANSFER', color: 'mint',
    vitals: ['체중', '60', 'kg'], summary: 'Dopamine',
    steps: [
      {
        drug: 'dopamine', label: '이송 중 유지 처방', dose: 5, doseUnit: 'mcg/kg/min',
        note: '이미 주입 중인 Dopamine · 이동 중 유지할 처방 확인',
        lines: ['시술실에서 환자를 받을 준비가 됐대요. 이송 간호사가 현재 주입 중인 Dopamine의 처방과 유량을 함께 알려 달라고 합니다.',
          '유지 처방은 5 mcg/kg/min이고 기준 체중은 60 kg이에요. 라벨을 보고 이송 인계서에 적을 펌프 속도를 계산해 주세요.'],
        retry: ['5 mcg는 체중 1 kg당 분당 용량이에요. 먼저 체중 60 kg을 곱해 보세요.', '시간당 필요한 mcg를 구한 뒤 혼합액 농도의 질량 단위도 mcg로 맞춰 보세요.'],
        success: '환자와 함께 이동하는 펌프의 약물명, 처방 용량, 유량을 같은 순서로 읽어 인계했어요.',
      },
    ],
  },
  {
    id: 10, title: '심실성 부정맥 후 전실', subtitle: '과거 투여내역에서 현재 유지 처방 찾기',
    patient: '66세 남자 · 심실성 부정맥 치료 후', weight: 78, badge: 'RHYTHM', color: 'peach',
    vitals: ['ECG', '관찰 중', '지속 모니터'], summary: 'Lidocaine',
    steps: [
      {
        drug: 'lidocaine', label: '전실 시 유지 속도', dose: 2, doseUnit: 'mg/min',
        note: '정맥 지속주입 · 부하 투여는 이전 부서에서 완료',
        lines: ['심실성 부정맥 치료를 받은 환자가 전실했어요. 응급실 기록의 일회 투여량과 펌프에 연결된 지속주입 약물이 모두 Lidocaine입니다.',
          '부하 투여는 완료됐고 현재 서명된 유지 처방은 2 mg/min입니다. 준비된 혼합액으로 시간당 유량을 확인해 주세요.'],
        retry: ['이번 처방은 mg/min이에요. 1시간에는 몇 mg이 필요한가요?', '이 백의 mg/mL로 나누면 펌프의 mL/hr가 나옵니다.'],
        success: '응급실의 일회 투여 기록과 병동에서 이어갈 지속주입 처방을 구분해 인계했어요.',
      },
    ],
  },
  {
    id: 11, title: '수술 후 야간 인수', subtitle: '진통제와 진정제의 개별 라벨 확인하기',
    patient: '61세 남자 · 복부 수술 후 · 기계환기', weight: 73, badge: 'POST-OP', color: 'lilac',
    vitals: ['호흡', '기계환기', '수술 후'], summary: 'Morphine · Midazolam',
    steps: [
      {
        drug: 'morphine', label: '진통제 라인', dose: 2, doseUnit: 'mg/hr',
        note: '수술 후 지속 진통 처방 · Morphine 라인 확인',
        lines: ['수술실에서 돌아온 환자가 기계환기 중이에요. 진통제와 진정제를 각각 다른 펌프로 인계받았습니다.',
          '먼저 진통제 Morphine입니다. 확인된 지속주입 처방은 2 mg/hr예요. 해당 라벨의 총량과 최종 부피로 첫 번째 펌프 속도를 구해 주세요.'],
        retry: ['처방은 mg/hr예요. 체중을 곱하거나 분을 시간으로 바꾸지 않습니다.', '처방의 2 mg/hr를 Morphine 라벨의 mg/mL로 나눠 주세요.'],
        success: '진통제 펌프의 처방과 설정을 확인했어요. 이제 진정제 라인을 따로 확인해 볼게요.',
      },
      {
        drug: 'midazolam', label: '진정제 라인', dose: 3, doseUnit: 'mg/hr',
        note: '현 처방의 단위는 mg/hr · 진정제 라벨로 다시 계산',
        lines: ['두 번째 펌프는 Midazolam입니다. 이전 근무자가 약품명 옆에 바이알 한 개의 함량을 메모해 뒀네요.',
          '이번 처방은 3 mg/hr입니다. 한 바이알의 함량 대신 펌프에 연결된 주사기의 총 약물량과 최종 부피로 계산해 주세요.'],
        retry: ['주사기에 담긴 총 약물량을 최종 부피로 나누어 농도를 구해 보세요.', '시간당 3 mg을 투여할 때 필요한 혼합액 부피를 구하면 됩니다.'],
        success: '두 약물의 이름과 유량을 각각 확인했어요. 인계 때에도 각 펌프의 라벨을 가리키며 읽을 수 있겠네요.',
      },
    ],
  },
];
