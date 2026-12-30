// 逆さ葬のアリス 公式ホームページ インタラクション制御
(() => {
  // 1. 館内放送の切り替え（丁寧でおかしい案内文）
  const broadcasts = [
    "本日、応接間の野は昼と夜が境目でくっきり分かれております。足元の電源コードにお気をつけください。",
    "3時の方角に乾いた海底がございます。水はございませんが、洗濯物はお取り込み不要です。",
    "館内のお手入れ（50体討伐）が完了いたしましたあとも、どうぞごゆっくりお歩きください。",
    "ただいま、通勤浴槽が列を作って出勤しております。湯加減は四十二度でございます。",
    "アプリの更新は自動で届きます。APKファイルを何度も入れ直していただく必要はございません。"
  ];
  let bcIdx = 0;
  const bcText = document.getElementById("broadcast-line");
  const bcBtn = document.getElementById("broadcast-next");
  if (bcBtn && bcText) {
    bcBtn.addEventListener("click", () => {
      bcIdx = (bcIdx + 1) % broadcasts.length;
      bcText.textContent = broadcasts[bcIdx];
    });
  }

  // 2. 主人公アリスの体力連動ランプ体験
  const hpSlider = document.getElementById("hp-slider");
  const hpReadout = document.getElementById("hp-readout");
  const lampHalo = document.getElementById("alice-lamp-halo");
  if (hpSlider && hpReadout && lampHalo) {
    const updateLamp = () => {
      const hp = Number(hpSlider.value);
      const ratio = hp / 100;
      hpReadout.textContent = `HP ${hp} / 100`;
      lampHalo.style.opacity = String(0.16 + ratio * 0.84);
      lampHalo.style.transform = `scale(${(0.62 + ratio * 0.48).toFixed(2)})`;
    };
    hpSlider.addEventListener("input", updateLamp);
    updateLamp();
  }

  // 3. 4つの技の切り替え（data/skills.json と同じ数値）
  const skillData = {
    skill_01: {
      name: "強斬り",
      stats: "倍率 2.5倍 ・ 待ち時間 4.0秒",
      look: "剣が一瞬だけ踏切の遮断機になり、前方に大きなダメージを与えます。",
      note: "「重い一撃」や攻撃後の「隙」が弱点の敵に当てると1.5倍の弱点ダメージになります。"
    },
    skill_02: {
      name: "回転斬り",
      stats: "倍率 1.5倍 ・ 待ち時間 6.0秒",
      look: "白い皿が周囲へ飛び散り、囲んでいる敵すべてにダメージを与えます。",
      note: "レベル1の通勤浴槽の群れ（HP 15）を1回でまとめて片付けられる頼もしい技です。"
    },
    skill_03: {
      name: "突進",
      stats: "倍率 1.2倍 ・ 待ち時間 5.0秒",
      look: "足元に廊下が敷かれ、その上を前へ素早く移動しながら当たった敵をなぎ払います。",
      note: "敵の予備動作を避ける移動にも、間合いを一気に詰める攻めにも使えます。"
    },
    skill_04: {
      name: "回復",
      stats: "HPを30回復 ・ 待ち時間 15.0秒",
      look: "胸の引き出しを開け、牛乳を1杯注いで飲んで体力を回復します。",
      note: "回復すると頭の電気スタンドの明かりもふっと明るさを取り戻します。"
    }
  };
  const skillTabs = document.querySelectorAll(".skill-tab");
  const skillName = document.getElementById("skill-name");
  const skillStats = document.getElementById("skill-stats");
  const skillLook = document.getElementById("skill-look");
  const skillNote = document.getElementById("skill-note");
  const aliceSprite = document.getElementById("alice-sprite");

  skillTabs.forEach((btn) => {
    btn.addEventListener("click", () => {
      const id = btn.getAttribute("data-skill");
      const info = skillData[id];
      if (!info) return;
      skillTabs.forEach((b) => {
        b.classList.toggle("is-active", b === btn);
        b.setAttribute("aria-selected", b === btn ? "true" : "false");
      });
      skillName.textContent = info.name;
      skillStats.textContent = info.stats;
      skillLook.textContent = info.look;
      skillNote.textContent = info.note;
      if (aliceSprite) {
        const key = id === "skill_04" ? "assets/hero_idle.png" : "assets/hero_attack.png";
        aliceSprite.src = (window.__ALICE_ASSETS && window.__ALICE_ASSETS[key]) || key;
      }
    });
  });

  // 4. フィールド＆昼夜スイッチの切り替え
  const fieldDefs = {
    parlor: {
      title: "応接間の野",
      desc: "草の模様の絨毯に、ソファ・柱時計・閉じた扉が立ち、空からシャンデリアの影が落ちます。昼の地面と夜の地面が境目でくっきり分かれ、夜の側ではアリスの頭の明かりが周囲を照らします。",
      feature: "地面2種（昼・夜）・大きな物4種・小さな物8種・小場面6つ",
      enemies: "通勤浴槽（70%）／ 馬脚電話（30%）",
      props: [
        { src: "assets/sofa.png", alt: "ソファ" },
        { src: "assets/clock.png", alt: "柱時計" },
        { src: "assets/door.png", alt: "閉じた扉" }
      ]
    },
    border: {
      title: "境目（幅2,700画素・ゆるやかな曲線）",
      desc: "応接間の野から3時の方角へ約20秒歩くと、2つの景色が重なる境目に入ります。濡れたシャツを着て干されたソファが並び、両方のフィールドの敵が混ざって現れます。",
      feature: "2つの地面が混ざり、濡れたシャツを着たソファが出現",
      enemies: "応接間の野と乾いた海底の敵（計4種類）が混在",
      props: [
        { src: "assets/sofa_in_wet_shirt.png", alt: "濡れたシャツを着たソファ" },
        { src: "assets/laundry.png", alt: "物干し" },
        { src: "assets/clock.png", alt: "柱時計" }
      ]
    },
    seabed: {
      title: "乾いた海底",
      desc: "水のない砂の海底に、物干し・サンゴ・洗濯表示の付いた岩・沈没船が並びます。沈没船の甲板にはシーツが干してあります。",
      feature: "地面2種（砂・甲板）・大きな物4種・小さな物8種・小場面6つ",
      enemies: "溺れ傘（70%）／ 洗濯ばさみ蟹（30%）",
      props: [
        { src: "assets/shipwreck.png", alt: "沈没船" },
        { src: "assets/laundry.png", alt: "物干し" },
        { src: "assets/coral.png", alt: "サンゴ" }
      ]
    }
  };

  let currentField = "parlor";
  let parlorNight = false;
  const fieldShowcase = document.getElementById("field-showcase");
  const fieldProps = document.getElementById("field-props");
  const fieldTitle = document.getElementById("field-title");
  const fieldDesc = document.getElementById("field-desc");
  const fieldFeature = document.getElementById("field-feature");
  const fieldEnemies = document.getElementById("field-enemies");
  const dayNightBtn = document.getElementById("day-night-toggle");
  const dayNightLabel = document.getElementById("day-night-label");
  const fieldBtns = document.querySelectorAll(".field-btn");

  const renderField = () => {
    const def = fieldDefs[currentField];
    if (!def || !fieldShowcase) return;
    const mode = currentField === "parlor" ? (parlorNight ? "parlor-night" : "parlor-day") : currentField;
    fieldShowcase.setAttribute("data-mode", mode);
    fieldTitle.textContent = def.title;
    fieldDesc.textContent = def.desc;
    fieldFeature.textContent = def.feature;
    fieldEnemies.textContent = def.enemies;

    fieldProps.innerHTML = "";
    def.props.forEach((p) => {
      const img = document.createElement("img");
      img.src = (window.__ALICE_ASSETS && window.__ALICE_ASSETS[p.src]) || p.src;
      img.alt = p.alt;
      fieldProps.appendChild(img);
    });

    if (dayNightBtn) {
      dayNightBtn.style.visibility = currentField === "parlor" ? "visible" : "hidden";
    }
    if (dayNightLabel) {
      dayNightLabel.textContent = parlorNight ? "夜の地面（明かり表示）" : "昼の地面";
    }
  };

  fieldBtns.forEach((btn) => {
    btn.addEventListener("click", () => {
      currentField = btn.getAttribute("data-field") || "parlor";
      fieldBtns.forEach((b) => b.classList.toggle("is-active", b === btn));
      renderField();
    });
  });

  if (dayNightBtn) {
    dayNightBtn.addEventListener("click", () => {
      parlorNight = !parlorNight;
      renderField();
    });
  }
  renderField();

  // 5. 敵の「合図を見る」トグル
  document.querySelectorAll(".enemy-card").forEach((card) => {
    const img = card.querySelector(".enemy-media img");
    const btn = card.querySelector(".signal-toggle");
    if (!img || !btn) return;
    btn.addEventListener("click", () => {
      const showingSignal = card.classList.toggle("is-signal");
      const targetSrc = showingSignal ? img.getAttribute("data-signal") : img.getAttribute("data-normal");
      if (targetSrc) {
        img.src = (window.__ALICE_ASSETS && window.__ALICE_ASSETS[targetSrc]) || targetSrc;
      }
      btn.textContent = showingSignal ? "通常の姿に戻す" : "合図を見る";
    });
  });
})();
