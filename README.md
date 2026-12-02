# rp-setup

Raspberry Pi の環境セットアップ用のスクリプト集です。
Git が入っていないラズパイでも、コマンド 1 行で取り込めます。取り込んだあとは `rp-update` で GitHub の最新に追従します。

## はじめて使うとき

ラズパイをインターネットにつないだ状態で、**sudo を付けずに**次を実行します。

```bash
curl -fsSL https://raw.githubusercontent.com/kwaka1208/rp-setup/main/bootstrap.sh | bash
```

curl が無い場合は wget でも同じです。

```bash
wget -qO- https://raw.githubusercontent.com/kwaka1208/rp-setup/main/bootstrap.sh | bash
```

これで次のことが自動で行われます。

1. git が無ければ apt でインストール（ここで sudo のパスワードを聞かれることがあります）
2. このリポジトリを `~/rp-setup` に clone
3. `bin/` のコマンドと `rp-update` を `/usr/local/bin` に登録

## 更新するとき

```bash
rp-update
```

GitHub の最新を取り込み（`git pull --ff-only`）、コマンドの登録をやり直します。

- `bin/` に増えたファイルは、新しいコマンドとして登録されます
- `bin/` から消えたファイルは、コマンドも消えます
- ラズパイ上で直接ファイルを書き換えていると、上書きしないよう更新を止めます。変更は GitHub 側で行ってください

## コマンドを追加するには

`bin/` にスクリプトを置いて push するだけです。拡張子を外した名前でコマンドになります（`bin/netmode.sh` → `netmode`）。
実行権限は `rp-update` が付けるので、付け忘れても動きます。

## 入っているコマンド

| コマンド | 内容 |
| --- | --- |
| `rp-update` | このリポジトリを最新にして、コマンドを登録し直す |
| `netmode` | Wi-Fi のオン／オフ、有線 LAN の固定 IP／DHCP を切り替える（`netmode help` で使い方） |

## 設定を変えたいとき

bootstrap の前に環境変数で指定できます。

| 変数 | 既定値 | 内容 |
| --- | --- | --- |
| `RP_SETUP_DIR` | `~/rp-setup` | 置き場所 |
| `RP_SETUP_BRANCH` | `main` | 取り込むブランチ |
| `RP_SETUP_REPO` | `https://github.com/kwaka1208/rp-setup.git` | 取り込むリポジトリ |

例：`curl -fsSL https://raw.githubusercontent.com/kwaka1208/rp-setup/main/bootstrap.sh | RP_SETUP_BRANCH=dev bash`

## 注意

- 必ず一般ユーザーで実行してください。sudo で実行すると、ファイルの持ち主が root になって以後の更新に毎回 sudo が要るため、スクリプト側で止めています。
- `~/rp-setup` が Git 管理でないフォルダとして既にある場合は、上書きせずに止まります。
- bootstrap は何度実行しても大丈夫です。2 回目以降は更新だけを行います。
