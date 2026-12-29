import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';

import '../../../core/controllers/app_controller.dart';
import '../../../core/services/network_proxy.dart';
import '../common/tag_pill.dart';

class ProxySettingField extends StatefulWidget {
  const ProxySettingField({super.key, required this.controller});

  final AppController controller;

  @override
  State<ProxySettingField> createState() => _ProxySettingFieldState();
}

class _ProxySettingFieldState extends State<ProxySettingField> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  ProxyProtocol _protocol = ProxyProtocol.http;
  String? _error;
  String? _busyAction;
  ProxyTestResult? _testResult;

  bool get _busy => _busyAction != null;

  ProxyEndpoint? get _savedEndpoint {
    try {
      return ProxyEndpoint.tryParse(widget.controller.proxyUrl);
    } on FormatException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    final endpoint = _savedEndpoint;
    _protocol = endpoint?.protocol ?? ProxyProtocol.http;
    _host = TextEditingController(text: endpoint?.host ?? '');
    _port = TextEditingController(
      text: endpoint == null ? '' : '${endpoint.port}',
    );
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  String? _validatedUrl() {
    try {
      final url = normalizeProxyParts(_protocol, _host.text, _port.text);
      if (mounted) {
        setState(() {
          _error = null;
          _testResult = null;
        });
      }
      return url;
    } on FormatException catch (error) {
      setState(() {
        _error = error.message;
        _testResult = null;
      });
      return null;
    }
  }

  Future<void> _run(String action, Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busyAction = action);
    try {
      await work();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '操作失败，请稍后重试。');
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _test() async {
    final url = _validatedUrl();
    if (url == null) return;
    await _run('test', () async {
      final result = await widget.controller.testProxy(url);
      if (!mounted) return;
      setState(() {
        _testResult = result;
        _error = result.ok ? null : result.message;
      });
    });
  }

  Future<void> _save() async {
    final url = _validatedUrl();
    if (url == null) return;
    await _run('save', () async {
      await widget.controller.setProxyUrl(url);
      if (!mounted) return;
      final endpoint = ProxyEndpoint.tryParse(url);
      setState(() {
        _error = null;
        _testResult = null;
        if (endpoint != null) {
          _protocol = endpoint.protocol;
          _host.text = endpoint.host;
          _port.text = '${endpoint.port}';
        }
      });
      showTrToast(context, '代理已保存并应用：$url');
    });
  }

  Future<void> _clear() async {
    await _run('clear', () async {
      await widget.controller.setProxyUrl('');
      if (!mounted) return;
      setState(() {
        _protocol = ProxyProtocol.http;
        _host.clear();
        _port.clear();
        _error = null;
        _testResult = null;
      });
      showTrToast(context, '已清除代理设置，应用将直连 pixiv。');
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final protocolField = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in ProxyProtocol.values)
          TagPill(
            label: item.label,
            dense: true,
            selected: _protocol == item,
            onTap: _busy
                ? null
                : () => setState(() {
                    _protocol = item;
                    _testResult = null;
                  }),
          ),
      ],
    );
    final protocolBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: adaptive.space(4),
            bottom: adaptive.space(5),
          ),
          child: TrText('协议', style: ui.caption),
        ),
        protocolField,
      ],
    );
    final hostField = TrInput(
      controller: _host,
      label: 'IP / 主机',
      hint: '127.0.0.1',
      icon: LucideIcons.globe,
      enabled: !_busy,
      onSubmitted: (_) => _test(),
    );
    final portField = TrInput(
      controller: _port,
      label: '端口',
      hint: '7897',
      keyboardType: TextInputType.number,
      enabled: !_busy,
      onSubmitted: (_) => _test(),
    );
    return TrColumn(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 5,
      children: [
        Row(
          children: [
            TrIcon(LucideIcons.globe, size: 16, color: context.accent),
            SizedBox(width: adaptive.space(8)),
            TrText(
              '代理连接',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ui.ink,
              ),
            ),
            const Spacer(),
            if (widget.controller.proxyUrl != null)
              TextButton(
                onPressed: _busy ? null : _clear,
                child: const TrText('清除代理', autoContrast: false),
              ),
          ],
        ),
        TrText(
          '分别填写协议、IP（或主机）与端口，支持 HTTP 与 SOCKS5。保存后 API、图片与动图下载都会立即使用该代理；「测试连接」会用当前输入请求一次 pixiv，但不会保存。',
          style: ui.caption.copyWith(height: 1.5),
        ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(7)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 540) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    protocolBlock,
                    SizedBox(height: adaptive.space(10)),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: hostField),
                        SizedBox(width: adaptive.space(10)),
                        SizedBox(
                          width: adaptive.componentSize(100),
                          child: portField,
                        ),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: adaptive.componentSize(174),
                    child: protocolBlock,
                  ),
                  SizedBox(width: adaptive.space(10)),
                  Expanded(child: hostField),
                  SizedBox(width: adaptive.space(10)),
                  SizedBox(
                    width: adaptive.componentSize(100),
                    child: portField,
                  ),
                ],
              );
            },
          ),
        ),
        if (_testResult != null)
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(7)),
            child: TrNotice(
              _testResult!.ok
                  ? '${_testResult!.message} · 尚未保存'
                  : _testResult!.message,
              tone: _testResult!.ok ? TrTone.success : TrTone.danger,
            ),
          )
        else if (_error != null)
          Padding(
            padding: EdgeInsets.only(top: adaptive.space(7)),
            child: TrNotice(_error!, tone: TrTone.danger),
          ),
        Padding(
          padding: EdgeInsets.only(top: adaptive.space(7)),
          child: Wrap(
            spacing: 9,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TrButton(
                '测试连接',
                style: TrButtonStyle.secondary,
                icon: LucideIcons.globe,
                loading: _busyAction == 'test',
                onPressed: _busy ? null : _test,
              ),
              TrButton(
                '保存并应用',
                icon: LucideIcons.check,
                loading: _busyAction == 'save',
                onPressed: _busy ? null : _save,
              ),
              if (widget.controller.proxyUrl != null)
                TrText('已生效：${widget.controller.proxyUrl}', style: ui.caption),
            ],
          ),
        ),
      ],
    );
  }
}
