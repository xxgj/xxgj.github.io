---
author: "xxgj"
title: "我的 Beangulp 记账方式"
date: 2027-01-01T22:09:21+08:00
categories:
- 效率
tags: [
    "Beancount",
    "Beangulp",
    "记账",
]
---

> 每个人的记账方式各有不同，本文仅分享我个人的记账流程；文中包含自己使用 AI 辅助开发的开源工具。

## 前言

毕业之后我在一家比较崇尚节俭的公司工作，每周团队内部都会复盘团队过去一周、过去一个月的开销，耳濡目染之下，对开源节流也有了一些自己的理解。

最早是从 [BYVoid](https://byvoid.com) 的博客 [Beancount複式記賬（一）：爲什麼](https://byvoid.com/zht/blog/beancount-bookkeeping-1/) 了解到的 [Beancount](https://beancount.github.io/docs/)，对其中的很多观念甚是认同，比如开源、纯文本、复式簿记，等等。

我想相关的概念前人之述备矣，本篇主要想聊聊如何将账单导入到 Beancount 中。

一开始使用的是 [double-entry-generator](https://github.com/deb-sig/double-entry-generator)，相当不错的工具，我自己也用了很长时间。但随着账单越来越多，一些个性化的需求慢慢不太能够满足，比如我希望按金额以及付款账户对某笔账单做更细粒度的分类，再比如我希望按 [Payee & Narration](https://beancount.github.io/docs/beancount_design_doc/#payee-narration) 对导入的账单排序 [^1]。

[^1]: 原因是有时在某一个平台的消费可能属于不同的类别，在核对时如果账单排到一起，对我而言会方便些许。

原本希望尝试给 double-entry-generator 贡献 PR，但在做了一些调研后发现，Beancount 官方也维护了一个账单导入框架 [beangulp](https://github.com/beancount/beangulp)。

最近 AI 越来越厉害，想着自己的需求可能比较独特，不如试试自己用 AI 来实现看看。

## 开发

我很喜欢 Arch Linux 的理念：Arch Linux is intentionally minimal, and is meant to be configured by the user during installation to add only what is needed. [^2]

[^2]: https://en.wikipedia.org/wiki/Arch_Linux

希望借着 beangulp，尽量不在上面加太多复杂的抽象：对我个人来说，不做专门的配置文件 DSL，也不引入复杂的规则引擎，需要什么逻辑直接写 Python 函数会更顺手一些 [^3]。

用 AI 简单快速写了一版：[beangulp-cn-importers](https://github.com/xxgj/beangulp-cn-importers) [^4]。

[^3]: 第一版核心的导入逻辑总共只有几十行。
[^4]: 目前仅仅实现了我自己用的工行卡 😅

## 使用

整套流程的数据流向大概是这样：

```text
+-----------------------+
|       CSV 账单        |
+-----------------------+
            |
            v
+-----------------------+
| beangulp-cn-importers |
+-----------------------+
            |
            v
+-----------------------+
|  finalize (规则分类)  |
+-----------------------+
            |
            v
+-----------------------+
|      sort (排序)      |
+-----------------------+
            |
            v
+-----------------------+
|      .beancount       |
+-----------------------+
            |
            v
+-----------------------+
|         fava          |
+-----------------------+
```

先初始化项目并生成 `import.py`：

```sh
uv init my-beangulp && \
cd my-beangulp && \
uv add beangulp-cn-importers && \
beangulp-cn-importers init --importer icbc-debit > import.py
```

`import.py` 中提供了若干方法，我个人用到的主要是 `def finalize(txn, row)`，用来做比较简单的自动分类：

```py
@dataclass
class Rule:
    condition: Callable
    category: str
    meta: dict


RULES = [
    Rule(
        category="Assets:Transfers:ICBC",
        condition=lambda r: "1111****2222" in r.payee_account and r.amount < 0,
        meta={"note": "💳 信用卡还款"},
    ),
    Rule(
        category="Expenses:Traffic",
        condition=lambda r: any(k in r.narration for k in ("地铁", "滴滴出行", "铁路")),
        meta={"note": "🚗 交通"},
    ),
    # ... 更多规则
    Rule(
        category="Expenses:Groceries",
        condition=lambda r: True,
        meta={"note": "🤔 UNCERTAIN"},
    ),
]


def categorize(row) -> Rule:
    for rule in RULES:
        if rule.condition(row):
            return rule
    return RULES[-1]


def finalize(txn, row):
    rule = categorize(row)
    txn.postings.append(
        data.Posting(
            rule.category,
            -txn.postings[0].units,
            None,
            None,
            None,
            rule.meta.copy(),
        )
    )
    return txn
```

还有 `def sort(entries: data.Entries, reverse: bool = False)`，用于对账单排序：

```py
def sort(entries: data.Entries, reverse: bool = False) -> None:
    entries.sort(
        key=lambda entry: (
            getattr(entry, "payee", None) or getattr(entry, "narration", None) or ""
        ),
        reverse=reverse,
    )
```

我个人比较喜欢把重复命令塞进 `Makefile` [^5]：

[^5]: 特别是个人项目，也没有太多讲究……

```makefile
.PHONY: check fava icbc
check:
	@bean-format -i ./transactions/$$(date +%Y-%m).beancount
	@bean-check main.beancount

fava: check
	@fava main.beancount

icbc:
	uv run python import.py extract ~/Downloads > ./transactions/$$(date +%Y-%m).beancount
	uv run python import.py archive ~/Downloads --destination ./documents
```

我个人比较习惯每个月月底记账，简单的流程大概是：

1. 网银下载 CSV，`make icbc` 导入，然后归档 [^6]。
2. 检查账单里面没匹配的流水 [^7]，有需要的话往 `RULES` 里补一些新规则。
3. `make fava` 检查报表，看看按月按周的趋势情况。

[^6]: 这里用 `>` 直接覆盖当月文件，目前适用于单卡月底一次性导入；多卡或分批导入时可以按卡拆分文件或改用追加写入。
[^7]: 按照上述 `RULES`，`metadata` 中应该会包含 `{"note": "🤔 UNCERTAIN"}`。

## 最后

有任何想法、建议或问题，欢迎在评论区留言。
