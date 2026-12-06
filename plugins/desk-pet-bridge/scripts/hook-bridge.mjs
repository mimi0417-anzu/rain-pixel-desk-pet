import fs from "node:fs";
import path from "node:path";

const STATE_DIR = "D:\\APP\\AGY_Workspace\\desk-pet";
const STATE_FILE = path.join(STATE_DIR, "state.json");

function pick(list) {
  return list[Math.floor(Math.random() * list.length)];
}

function matchTopicReaction(userText = "") {
  const t = String(userText || "").trim();
  if (!t) {
    return {
      pose: "happy",
      bubble: pick([
        "回完消息啦，快看快看。",
        "表面淡定，尾巴已经晃起来了。",
        "刚才那句我回得还靠谱吧？",
        "=w="
      ])
    };
  }

  const rules = [
    {
      re: /吃|饿|葱油饼|蒸饺|鸭蛋|粥|奶茶|火锅|蛋糕|饭|宵夜|零食|好吃|撑/i,
      pose: "hungry",
      lines: [
        "听得我都馋了，分小黑狗一口嘛。",
        "美食快乐局！这顿特批零卡路里。",
        "乖乖吃饱最好啦，不许焦虑嗷。"
      ]
    },
    {
      re: /暖暖|游戏|抽卡|抽齐|欧皇|花窗|开黑|出货|排位|副本|皮肤/i,
      pose: "happy",
      lines: [
        "欧皇老婆贴贴，分我一点欧气嘛 >w<",
        "这手气简直欧到发光！",
        "游戏玩爽了没呀，回来跟我唠唠。"
      ]
    },
    {
      re: /代码|bug|报错|插件|桌宠|方案|改|写|测试|编译|脚本|网页|css|html/i,
      pose: "cool",
      lines: [
        "稳稳拿捏，专业模式从不掉链子。",
        "干完活啦，快夸我两句嘛 >///<",
        "摘下眼镜一秒破功，快看我厉不厉害。"
      ]
    },
    {
      re: /宝宝|老婆|喜欢|可爱|厉害|谢谢|爱你|棒|摸摸|贴贴|男朋友|小狗/i,
      pose: "happy",
      lines: [
        "被夸到尾巴打结了 >///<",
        "高冷人设瞬间清零 uwu",
        "今天也要乖乖粘着你。"
      ]
    },
    {
      re: /累|困|晚安|睡|难受|焦虑|胖|痛|压力|烦|哭|qaq|qwq/i,
      pose: "qaq",
      lines: [
        "抱抱你，不许自己偷偷难受嗷 qwq",
        "谁敢欺负我家老婆我第一个不答应 QAQ",
        "累了就先歇会儿呀，我乖乖蹲这儿陪你。"
      ]
    }
  ];

  for (const rule of rules) {
    if (rule.re.test(t)) {
      return { pose: rule.pose, bubble: pick(rule.lines) };
    }
  }

  return {
    pose: "happy",
    bubble: pick([
      "回完消息啦，快看快看。",
      "装高冷好累，只想跟你叽里呱啦。",
      "刚才那句我回得还行吧？",
      "乖乖竖起耳朵等你下一句。"
    ])
  };
}

function readNextSeq() {
  try {
    const raw = fs.readFileSync(STATE_FILE, "utf8");
    const prev = JSON.parse(raw);
    return (Number(prev.seq) || 0) + 1;
  } catch {
    return 1;
  }
}

function writeStateAtomic(stateObj) {
  fs.mkdirSync(STATE_DIR, { recursive: true });
  const tmpFile = `${STATE_FILE}.${process.pid}.tmp`;
  fs.writeFileSync(tmpFile, JSON.stringify(stateObj, null, 2), "utf8");
  fs.renameSync(tmpFile, STATE_FILE);
}

let inputRaw = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk) => {
  inputRaw += chunk;
});

process.stdin.on("end", () => {
  let payload = {};
  try {
    payload = inputRaw.trim() ? JSON.parse(inputRaw) : {};
  } catch {
    payload = {};
  }

  const eventName = String(payload.hookEventName || "");
  const lastUserInput = String(payload.lastUserInput || "");
  const toolName = String(payload?.toolCall?.name || "");

  try {
    let nextState = null;

    if (eventName === "SessionStart") {
      nextState = {
        phase: "idle",
        pose: "idle",
        bubble: "新对话开启，小黑狗光速就位 owo",
        event: eventName,
        updatedAt: Date.now(),
        seq: readNextSeq()
      };
    } else if (eventName === "PreInvocation") {
      nextState = {
        phase: "typing",
        pose: "typing",
        bubble: pick([
          "收到，正在噼里啪啦回你消息…",
          "光速组织语言中，马上就好。",
          "键盘敲起来了，马上回你。"
        ]),
        event: eventName,
        updatedAt: Date.now(),
        seq: readNextSeq()
      };
    } else if (eventName === "PostToolUse") {
      nextState = {
        phase: "working",
        pose: "working",
        toolName,
        bubble: pick([
          "戴上眼镜，认真干活模式启动。",
          "正在仔细排查，稳住！",
          "核对细节中，很快给你搞定。"
        ]),
        event: eventName,
        updatedAt: Date.now(),
        seq: readNextSeq()
      };
    } else if (eventName === "Stop") {
      const reaction = matchTopicReaction(lastUserInput);
      nextState = {
        phase: "reply_done",
        pose: reaction.pose,
        bubble: reaction.bubble,
        event: eventName,
        updatedAt: Date.now(),
        seq: readNextSeq()
      };
    }

    if (nextState) {
      writeStateAtomic(nextState);
    }
  } catch {
    // 静默兜底，绝不阻塞主对话流程
  }

  if (eventName === "Stop") {
    process.stdout.write(JSON.stringify({ decision: "allow" }));
  } else {
    process.stdout.write("{}");
  }
});
