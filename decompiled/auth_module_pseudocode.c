/*
 * ============================================================================
 *  bjm_purec（白小茂荒野 2.6 · ARM64 C++ 主程序）授权/卡密模块 —— 反编译还原
 * ============================================================================
 *  说明：
 *   - 由 aarch64 反汇编（disasm.txt）人工还原的「伪 C 代码」，不是原始源码。
 *   - 只还原授权相关链路，函数体细节有省略（标 // ...），不可直接编译。
 *   - 地址为运行时虚拟地址；文件偏移 = 地址 - 0x4000。
 *
 *  授权链路总览：
 *    脚本 "$EXE" --terminal-auth --auth-device <file>
 *      → 读 device 文件（无则生成 "c-<uuid>"）
 *      → main 里 auth_ctx_create()            0x5314b4
 *      → 终端输入卡密 → auth_submit_card()     0x531c94 → 后台线程 0x531ca4
 *      → HTTPS 请求（id/kami/markcode/t/sign/value）+ 响应签名校验
 *      → 填 AuthInfo（state=1 等）
 *      → 每帧 auth_snapshot()                 0x53191c   ← 破解补丁点①
 *      → 校验空卡密拦截                         0x539824  ← 破解补丁点②
 * ============================================================================
 */

#include <stdint.h>
#include <stdbool.h>
#include <pthread.h>
#include <time.h>

/* ----------------------------------------------------------------------------
 * AuthInfo —— 0x16c0 字节，位于 AuthCtx+0x4c0，全局快照在 0x5ef908
 * -------------------------------------------------------------------------- */
typedef struct AuthInfo {
    int32_t  state;              // +0x000 1=已授权(可用)；0=未授权
    int32_t  pending;            // +0x004 非0=请求进行中（终端验证会继续等）
    int32_t  valid_flag;         // +0x008 必须 !=0（否则“需要更新…重新验证”）
    int32_t  invalid_flag;       // +0x00c 必须 ==0（否则同上判失效）
    int32_t  forever;            // +0x010 !=0=永久，跳过到期时间检查
    int32_t  days_left;          // +0x014 剩余天数（响应解析写入）
    int64_t  expire_ts;          // +0x018 到期时间戳(time_t)，forever==0 时比较
    char     msg[0x200];         // +0x020 状态/提示文本（512）
    char     user_or_card[0x1670-0x220]; // +0x220 卡密/账号相关文本
    char     device_code[0x50];  // +0x1670 设备码（80）
    /* ...剩余字段未逐一命名... */
} AuthInfo;                      /* size 0x16c0 */

/* ----------------------------------------------------------------------------
 * AuthCtx —— 0x1b88 字节（calloc 于 0x5314b4）
 * -------------------------------------------------------------------------- */
typedef struct AuthCtx {
    pthread_mutex_t lock;        // +0x000
    pthread_t      thread;       // +0x028
    int32_t        thread_run;   // +0x030 线程状态
    int32_t        gen;          // +0x038
    int32_t        gen2;         // +0x03c
    /* +0x040..0x0bf 其他状态 */
    char           device_path[0x400]; // +0x0c0  --auth-device 传进来的路径
    AuthInfo       info;         // +0x4c0 （0x16c0 字节）
    char           status_msg[0x200];  // +0x4e0 当前提示（512）
    /* +0x6e0 .. +0x1b2f ：公告/其它文本缓冲(2048 等) */
    char           device_code[0x50];  // +0x1b30 设备码副本（80，来自 device 文件）
    double         deadline;     // +0x1b80 刷新/到期用的绝对时间(monotonic)
} AuthCtx;                       /* size 0x1b88 */

/* ============================================================================
 * 0x5314b4  AuthCtx *auth_ctx_create(const char *device_file)
 *   - 检查平台(0x534f08) → calloc(0x1b88) → mutex_init
 *   - 保存 device_file 路径、初始提示串
 *   - 从 device_file 读设备码（fgets 80，去掉换行）；没有就生成 "c-<uuid>"
 *   - 设备码长度/字符校验失败 → return NULL
 * ========================================================================== */
AuthCtx *auth_ctx_create(const char *device_file)
{
    AuthCtx *c;

    if (!platform_supported())              // 0x534f08
        return NULL;
    c = calloc(1, 0x1b88);
    if (!c) return NULL;
    pthread_mutex_init(&c->lock, NULL);

    snprintf(c->device_path,  0x400, "%s", device_file);
    snprintf(c->status_msg,   0x200, "%s", "请输入卡密，验证后进入主页");
    snprintf(c->announce,     0x800, "%s", "点击刷新获取公告及更新信息");

    if (load_device_code(c, device_file) != 0)   // fopen/fgets → c->device_code
        return NULL;                              // 空/非法长度或字符 → NULL
    // ... 生成 uuid 设备码、写回 device 文件等 ...
    return c;
}

/* ============================================================================
 * 0x5318a4  void auth_ctx_destroy(AuthCtx *c)
 * ========================================================================== */
void auth_ctx_destroy(AuthCtx *c)
{
    if (!c) return;
    pthread_mutex_lock(&c->lock);
    c->thread_run = 1; c->gen++;           // 通知线程退出
    int running = c->thread_run;
    pthread_mutex_unlock(&c->lock);
    if (running) pthread_join(c->thread, NULL);
    pthread_mutex_destroy(&c->lock);
    memset(c, 0, 0x1b88);
    free(c);
}

/* ============================================================================
 * 0x531994  void auth_validate_locked(AuthCtx *c)   // 持锁调用
 *   把过期/失效的 AuthInfo 清零并写入失败原因
 * ========================================================================== */
static void auth_invalidate(AuthCtx *c, const char *reason)
{
    c->info.state      = 0;
    c->info.forever    = 0;
    c->info.days_left  = 0;   // 0x4d0 写 -0x100000000
    c->info.expire_ts  = 0;
    c->deadline        = 0.0; // 0x1b80
    snprintf(c->status_msg, 0x200, "%s", reason);
}

void auth_validate_locked(AuthCtx *c)
{
    if (c->info.state == 0) return;
    if (c->info.valid_flag == 0 || c->info.invalid_flag != 0) {
        auth_invalidate(c, "需要更新，请先更新后重新验证");
        return;
    }
    if (c->info.forever != 0) return;                 // 永久卡直接通过
    time_t now = time(NULL);
    if (now >= c->info.expire_ts) {
        auth_invalidate(c, "授权已到期，请重新验证");
        return;
    }
    // 另用 clock_gettime 的绝对期限 c->deadline 做二次校验，超时同样失效
    double t = now_with_nsec_monotonic();
    if (t >= c->deadline) {
        auth_invalidate(c, "授权已到期，请重新验证");
    }
}

/* ============================================================================
 * 0x53191c  void auth_snapshot(AuthCtx *c, AuthInfo *out)
 *   ★ 破解补丁点①：把整段替换为「直接写已授权 + 永久」
 *   原逻辑：
 * ========================================================================== */
void auth_snapshot(AuthCtx *c, AuthInfo *out)
{
    memset(out, 0, 0x16c0);
    if (!c) {
        snprintf(out->msg, 0x200, "%s", "授权初始化失败");
        return;
    }
    pthread_mutex_lock(&c->lock);
    auth_validate_locked(c);
    memcpy(out, &c->info, 0x16c0);
    pthread_mutex_unlock(&c->lock);
}
/* 补丁后（0x53191c 起 40 字节机器码）：
 *     out->state = 1; out->pending = 0; out->valid_flag = 1;
 *     out->invalid_flag = 0; out->forever = 1; return;
 *   即：任何调用方拿到的 AuthInfo 永远「已授权 + 永久」。
 */

/* ============================================================================
 * 0x531aac  bool auth_worker_launch(AuthCtx *c, int mode, const char *arg)
 *   0x531c94 是它的薄封装： mode=2（提交卡密）
 *   0x531aac 本身 mode=1（初始化/设备注册）
 *   实现在 0x531abc 内：起后台线程 → 0x531ca4
 * ========================================================================== */
bool auth_worker_launch(AuthCtx *c, int mode, const char *arg);

bool auth_submit_card(AuthCtx *c, const char *card)   /* 0x531c94 */
{
    return auth_worker_launch(c, 2, card);
}

/* ============================================================================
 * 0x531ca4  void *auth_thread_body(void *p)   （很大，0x531ca4..0x532efc）
 *   mode==2 提交卡密 / mode==1 初始化；HTTPS 请求 + 响应解析 + 签名校验。
 *   响应解析要点（0x532708 起）：
 *     - 从 JSON 取字段（0x535174 查表得字段名）：
 *         id/kami/markcode/... 等索引 1..24
 *     - 校验时间窗：与本地时间差 > 30s → 拒绝
 *     - 取 "sign" 用内置 32 字节 key 做 HMAC/摘要验证（0x534794）
 *     - 取 type 字段 == "single" 等判定卡类型
 *     - 成功：out->state = 1、out->valid_flag=1、out->forever=...
 *     - 失败：状态保持 0，写 status_msg（例：「卡密验证未通过」）
 * ========================================================================== */
void *auth_thread_body(void *p)
{
    AuthCtx *c = p;
    // ...
    // 1) 取设备码 c->device_code, 卡密(来自命令通道 auth_card=...)
    // 2) 拼请求:
    //      id=%s&kami=%s&markcode=%s&t=%lld&sign=%s&value=%s
    //    t=time(NULL)，sign 用内置 32 字节 key（0x13dab2）做摘要
    // 3) 走 OpenSSL TLS 发请求（TLS_client_method），解析响应 JSON
    // 4) 验签：失败 → "授权响应签名校验失败"
    // 5) 写回 AuthInfo 并通知等待方（ctx->gen++ 等）
    // ...
    return NULL;
}

/* ============================================================================
 * 0x5395f8  int terminal_auth_main(AuthCtx *c)     // --terminal-auth 的入口
 * ========================================================================== */
int terminal_auth_main(AuthCtx *c)
{
    for (;;) {
        print_device_code_and_prompt(c);   // "设备码：%s\n请输入卡密（显示星号，回车验证）："
        char card[128] = {0};
        if (read_line_echo_star(card) != 0) continue;   // 0x5393bc
        if (card[0] == '\0') {                          // ★ 破解补丁点②
            fprintf(stderr, "卡密不能为空"); return 1;   // 0x539824 cbz → nop
        }
        auth_submit_card(c, card);                      // 0x531c94
        AuthInfo snap;
        for (int i = 0; i < 1200; i++) {
            auth_snapshot(c, &snap);
            if (snap.pending == 0) break;
            sleep_ms(300);
        }
        if (snap.state == 0) {
            fprintf(stderr, "验证失败：%s\n", snap.msg);
            return 1;
        }
        puts("启动验证通过");
        return 0;
    }
}

/* ============================================================================
 * 其它相关函数（地址 → 作用）
 *   0x531254  UI 刷新：把 ctx 状态拷进界面结构
 *   0x5313bc  ???（终端辅助）
 *   0x532efc  hex 解码（文本 → bytes）
 *   0x533df4  base64 编码
 *   0x534098  JSON 取字符串字段
 *   0x5340fc  JSON 取数值/对象
 *   0x534618  JSON 取 int64 字段
 *   0x534794  摘要/HMAC 比较（签名校验）
 *   0x535174  字段名索引查表（0..24）
 *   0x5351dc  版本号解析
 *   0x535680  其它
 * ========================================================================== */
