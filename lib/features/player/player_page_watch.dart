part of 'player_page.dart';

extension _WatchTogether on _PlayerPageState {
  Map<String, dynamic> _roomSnapshot() => {
    'title': _currentItem?.title ?? _source.title,
    'ids': reliableIds(_currentItem?.providerIds ?? const {}),
    'season': _currentItem?.parentIndexNumber,
    'episode': _currentItem?.indexNumber,
    'duration': _duration.inMilliseconds,
    'position': _position.inMilliseconds,
    'playing': _playing && !_buffering,
    'speed': _speed,
  };

  Future<void> _followRoom(Map<String, dynamic> data, int latency) async {
    if (_isLeaving ||
        !_canSeek ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _buffering) {
      return;
    }
    final local = _roomSnapshot();
    final remoteDuration = data['duration'] as int;
    final duration = _duration.inMilliseconds;
    if (duration <= 0 || remoteDuration <= 0) return;
    final identity = compareIds(local['ids'], data['ids'] as Map);
    if (identity == IdentityAgreement.conflict ||
        (identity == IdentityAgreement.insufficient &&
            local['title'] != data['title']) ||
        local['season'] != data['season'] ||
        local['episode'] != data['episode'] ||
        (duration - remoteDuration).abs() > math.min(30000, duration * .02)) {
      throw const FormatException('影片、集数或版本时长不匹配，已退出一起看');
    }
    final playing = data['playing'] as bool;
    final speed = (data['speed'] as num).toDouble();
    if (!speed.isFinite || speed < .25 || speed > 8) {
      throw const FormatException('无效的房间倍速');
    }
    final run = _playbackRuns.run;
    bool active() =>
        mounted &&
        !_isLeaving &&
        _playbackRuns.run == run &&
        _room?.connected == true &&
        _room?.controlling == false;
    if ((speed - _speed).abs() > .01) {
      if (!await _dispatchSpeed(speed)) throw StateError('倍速同步失败');
      if (!active()) return;
      _updatePlayerState(() => _speed = speed);
    }
    final position =
        ((data['position'] as int) + (playing ? latency * speed : 0))
            .clamp(0, duration)
            .toDouble();
    if ((position - _position.inMilliseconds).abs() > (playing ? 1400 : 350)) {
      await _commitSeek(position, propagateFailure: true);
    }
    if (active() && _playing != playing) {
      await _control(playing ? 'play' : 'pause');
    }
  }

  Future<void> _showRoom() async {
    final room = _room ??= WatchRoom(_roomSnapshot, _followRoom, (message) {
      if (mounted && !_isLeaving) showCoveFeedback(context, message);
    });
    try {
      await _withPlayerControlPanel(
        () => showDialog<void>(
          context: _playerModalContext,
          builder: (_) => _RoomDialog(room),
        ),
      );
    } finally {
      _restoreRemoteFocus();
    }
  }
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog(this.room);
  final WatchRoom room;
  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  final _invite = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  Future<void> _connect(String? invite) async {
    setState(() => _error = null);
    try {
      await widget.room.connect(invite);
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = error is FormatException
              ? error.message
              : '连接失败，请检查局域网和邀请地址',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) => AlertDialog(
        title: const Text('一起看'),
        scrollable: true,
        content: SizedBox(
          width: 370,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (room.reconnecting) ...[
                const Text('连接中断，正在重新加入房间…'),
                const LinearProgressIndicator(),
                OutlinedButton(
                  onPressed: room.leave,
                  child: const Text('退出房间'),
                ),
              ] else if (!room.connected) ...[
                const Text('在同一局域网打开相同影片后，由一人创建房间，其他人粘贴邀请地址加入。'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: room.busy ? null : () => _connect(null),
                  child: const Text('创建房间'),
                ),
                TextField(
                  controller: _invite,
                  decoration: const InputDecoration(labelText: '邀请地址'),
                  autocorrect: false,
                ),
                OutlinedButton(
                  onPressed: room.busy ? null : () => _connect(_invite.text),
                  child: const Text('加入房间'),
                ),
                if (room.busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ] else ...[
                Text(room.controlling ? '你正在控制播放' : '正在跟随播放'),
                if (room.hosting) ...[
                  Text('已加入 ${room.guests} 人'),
                  SelectableText(room.address!),
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: room.address!),
                      );
                      if (context.mounted) showCoveFeedback(context, '已复制邀请地址');
                    },
                    child: const Text('复制邀请地址'),
                  ),
                  if (room.guests > 0)
                    TextButton(
                      onPressed: room.handOver,
                      child: Text(room.controlling ? '交给首位加入者控制' : '收回播放控制'),
                    ),
                ],
                OutlinedButton(
                  onPressed: room.leave,
                  child: Text(room.hosting ? '解散房间' : '退出房间'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
