import 'grouped.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform, debugPrint;
import 'package:flutter/services.dart';
import '../services/orchid_connect.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:miniaudio_player/miniaudio_player.dart' as mini;

import '../services/player_service.dart';
import 'content_drawer.dart';
import 'orchid_style.dart';
import 'spatial_audio_controls.dart';
import 'volume_builder.dart';

/// Device outputs, Orchid Connect handoff and shared listening controls.
void showAudioConnectSheet(
  BuildContext context,
  PlayerService player, {
  bool listenTogether = false,
}) {
  showOrchidActionDrawer(
    context,
    maxHeightFraction: .84,
    builder: (sheetContext, close) => _AudioConnectSheet(
      player: player,
      close: close,
      listenTogether: listenTogether,
    ),
  );
}

class _AudioConnectSheet extends StatefulWidget {
  final PlayerService player;
  final VoidCallback close;
  final bool listenTogether;
  const _AudioConnectSheet({
    required this.player,
    required this.close,
    required this.listenTogether,
  });

  @override
  State<_AudioConnectSheet> createState() => _AudioConnectSheetState();
}

class _AudioConnectSheetState extends State<_AudioConnectSheet> {
  static const _platform = MethodChannel('orchid/audio_routes');
  String? _message;
  bool _pipeline = false;
  bool _jamExpanded = false;
  String _jamCode = '';
  bool _networkExpanded = false;
  bool _refreshing = false;
  List<mini.AudioDevice> _audioOutputs=[];
  bool _outputsLoading=false;
  String? _outputError;
  @override
  void initState(){
    super.initState();
    _jamExpanded = widget.listenTogether;
    if (!widget.listenTogether) _loadOutputs();
  }
  Future<void> _loadOutputs() async{
    if(kIsWeb)return;
    setState(()=>_outputsLoading=true);
    try{
      final outputs=await widget.player.player.getAudioDevices();
      if (mounted) {
        setState(() {
          _audioOutputs = outputs;
          _outputError = null;
        });
      }
    }catch(e){
      if(mounted)setState(()=>_outputError='Audio output discovery unavailable: $e');
    }finally{
      if(mounted)setState(()=>_outputsLoading=false);
    }
  }
  Future<void> _selectOutput(mini.AudioDevice device) async{
    await _run(()=>widget.player.player.setAudioDevice(device));
    if(mounted)setState(()=>_networkExpanded=false);
  }

  Future<void> _refreshDevices() async {
    final connect=OrchidConnect.active;
    if(connect==null)return;
    setState(()=>_refreshing=true);
    try{await connect.refresh();}finally{if(mounted)setState(()=>_refreshing=false);}
  }

  Future<void> _run(Future<void> Function() action) async {
    try{await action();}
    catch(e){debugPrint('[Orchid Connect] $e');if(mounted)setState(()=>_message='$e');}
  }

  Widget _connectContent(OrchidConnect connect) => ListenableBuilder(
    listenable:connect,
    builder:(context,_) {
      final others=connect.devices.where((d)=>d['id']!=connect.deviceId).toList();
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if (!widget.listenTogether) ...[
        _section('Your Devices'),
        if(!connect.account.signedIn)
          _tile(LucideIcons.logIn,'Sign in to Orchid',
            'Your account is required for device transfer and Jams')
        else if(others.isEmpty)
          _tile(LucideIcons.monitor,'No other Orchid devices',
            'Open Orchid on another signed-in device'),
        for(final device in others)
          _tile(
            device['platform']=='web'?LucideIcons.globe:
              device['platform']=='ios'||device['platform']=='android'
                ?LucideIcons.smartphone:LucideIcons.monitor,
            device['name']?.toString()??'Orchid device',
            (device['playback'] is Map&&
             (device['playback'] as Map)['playing']==true)
              ? 'Currently playing · Tap to transfer'
              : 'Tap to play here',
            onTap:connect.working?null:()=>_run(()=>connect.transferTo(device['id'] as String)),
            trailing:Icon(LucideIcons.chevronRight,color:Theme.of(context).colorScheme.mutedForeground),
          ),
        ],
        if(connect.error!=null)
          Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:6),
            child:Text(connect.error!,style:TextStyle(fontSize:12,color:OrchidStyle.destructive(context)))),
        if (widget.listenTogether && !connect.account.signedIn)
          _tile(LucideIcons.logIn, 'Sign in to Orchid',
            'An account is required to start or join a Jam'),
        if (connect.account.signedIn) ...[
        if (!widget.listenTogether) _section('Listen Together'),
        _tile(LucideIcons.radio,connect.jamId==null?'Start a Jam':
          'Jam · ${connect.jamId}',
          connect.jamId==null?'Listen together in real time':
            '${connect.jamListeners} listening · ${connect.jamHost?'Hosting':'Joined'}',
          onTap:()=>setState(()=>_jamExpanded=!_jamExpanded),
          trailing:Icon(_jamExpanded?LucideIcons.chevronDown:LucideIcons.chevronRight,
            color:Theme.of(context).colorScheme.mutedForeground)),
        if(_jamExpanded)Padding(
          padding:const EdgeInsets.fromLTRB(22,4,22,16),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            if(connect.jamId==null)...[
              _action('Create Jam',()=>_run(connect.createJam)),
              const SizedBox(height:12),
              TextField(placeholder:const Text('Invite code'),
                onChanged:(value)=>_jamCode=value),
              const SizedBox(height:8),
              _action('Join Jam',()=>_run(()=>connect.joinJam(_jamCode))),
            ]else...[
              Text('Invite code: ${connect.jamId}',
                style:const TextStyle(fontSize:15)),
              const SizedBox(height:8),
              _action('Copy invite code',()=>Clipboard.setData(
                ClipboardData(text:connect.jamId!))),
              const SizedBox(height:8),
              _action(connect.jamHost?'End Jam':'Leave Jam',
                ()=>_run(connect.leaveJam)),
            ],
          ]),
        ),
        ],
      ]);
    },
  );

  Widget _action(String title,VoidCallback onTap) => GestureDetector(
    behavior:HitTestBehavior.opaque,onTap:onTap,
    child:Padding(padding:const EdgeInsets.symmetric(vertical:10),
      child:Text(title,style:TextStyle(
        color:Theme.of(context).colorScheme.primary,fontSize:15,fontWeight:FontWeight.w600))),
  );

  Future<void> _openSystemAudioSettings() async {
    try {
      await _platform.invokeMethod<void>('openAudioSettings');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Audio output settings are unavailable on this device.');
      }
    }
  }

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 18, 16, 8),
    child: Text(label, style: TextStyle(
      fontSize: 13, fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.mutedForeground)),
  );

  Widget _tile(IconData icon, String name, String description, {
    VoidCallback? onTap, Widget? trailing, Color? subtitleColor,
  }) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: SheetCard(radius: 18, child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(
            color: subtitleColor?.withValues(alpha: .18) ?? Theme.of(context).colorScheme.foreground.withValues(alpha: .08),
            shape: BoxShape.circle),
          child: Icon(icon, size: 21, color: subtitleColor ?? Theme.of(context).colorScheme.foreground)),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: TextStyle(
              color: Theme.of(context).colorScheme.foreground, fontSize: 16.5,
              fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(description, style: TextStyle(
              color: subtitleColor ?? Theme.of(context).colorScheme.mutedForeground,
              fontSize: 13)),
          ],
        )),
        if (trailing != null) ...[const SizedBox(width: 6), trailing],
      ]))),
    ),
  );

  Widget _pipelineControls() => ListenableBuilder(
    listenable: widget.player,
    builder: (_, __) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VolumeBuilder(player: widget.player, builder: (_, volume, onChanged) => Row(children: [
            const Icon(LucideIcons.volume2, size: 17),
            const SizedBox(width: 12),
            Expanded(child: Slider(
              min: 0, max: 1,
              value: SliderValue.single(volume),
              onChanged: (v) => onChanged(v.value),
            )),
            const SizedBox(width: 12),
            Text('${(volume * 100).round()}%',
              style: const TextStyle(fontSize: 12)),
          ])),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.player.toggleShuffle,
              child: Row(children: [
                Icon(LucideIcons.shuffle, size: 18,
                  color: widget.player.shuffleEnabled
                      ? Theme.of(context).colorScheme.primary : null),
                const SizedBox(width: 8),
                Text(widget.player.shuffleEnabled
                    ? 'Shuffle on' : 'Shuffle off'),
              ]),
            )),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.player.cycleRepeatMode,
              child: Row(children: [
                Icon(widget.player.repeatMode == OrchidRepeatMode.one
                    ? LucideIcons.repeat1 : LucideIcons.repeat,
                  size: 18,
                  color: widget.player.repeatMode != OrchidRepeatMode.off
                      ? Theme.of(context).colorScheme.primary : null),
                const SizedBox(width: 8),
                Text(widget.player.repeatMode == OrchidRepeatMode.one
                    ? 'Repeat one' : widget.player.repeatMode ==
                        OrchidRepeatMode.all ? 'Repeat all' : 'Repeat off'),
              ]),
            ),
          ]),
          const SizedBox(height:16),
          Row(children:[
            const Expanded(child:Text('Equalizer',style:TextStyle(fontWeight:FontWeight.w600))),
            _action(widget.player.eqEnabled?'On · Disable':'Off · Enable',
              ()=>_run(()=>widget.player.setEqEnabled(!widget.player.eqEnabled))),
          ]),
          Wrap(spacing:12,runSpacing:4,children:[
            for(final preset in PlayerService.eqPresets.keys)
              GestureDetector(
                onTap:()=>_run(()=>widget.player.setEqPreset(preset)),
                child:Padding(padding:const EdgeInsets.symmetric(vertical:6),
                  child:Text(preset,style:TextStyle(fontSize:12,
                    fontWeight:widget.player.eqPreset==preset?
                      FontWeight.w700:FontWeight.w400,
                    color:widget.player.eqPreset==preset?
                      Theme.of(context).colorScheme.primary:Theme.of(context).colorScheme.mutedForeground))),
              ),
          ]),
          if(widget.player.eqEnabled)...[
            const SizedBox(height:8),
            for(var i=0;i<10;i++)
              Row(children:[
                SizedBox(width:56,child:Text(
                  const ['31Hz','63Hz','125Hz','250Hz','500Hz','1k','2k','4k','8k','16k'][i],
                  style:const TextStyle(fontSize:11))),
                Expanded(child:Slider(
                  min:-12,max:12,
                  value:SliderValue.single(widget.player.activeEqBands[i]),
                  onChanged:(v)=>_run(()=>widget.player.setEqBand(i,v.value)),
                )),
                SizedBox(width:45,child:Text(
                  '${widget.player.activeEqBands[i].toStringAsFixed(1)}dB',
                  textAlign:TextAlign.end,
                  style:const TextStyle(fontSize:11))),
              ]),
          ],
          const SizedBox(height:8),
          Row(children:[
            const Expanded(child:Text('Volume normalization')),
            _action(widget.player.normalizationEnabled?'On':'Off',
              ()=>_run(()=>widget.player.setNormalization(!widget.player.normalizationEnabled))),
          ]),
          if (!kIsWeb) ...[
            const SizedBox(height: 12),
            SpatialAudioControls(
              mode: widget.player.spatialMode,
              onChanged: (mode) => _run(() => widget.player.setSpatialMode(mode)),
            ),
          ],
          const SizedBox(height:10),
          Row(children:[
            const Text('Crossfade',style:TextStyle(fontWeight:FontWeight.w600)),
            const Spacer(),
            Text('${widget.player.crossfadeSeconds.toStringAsFixed(1)}s',
              style:const TextStyle(fontSize:12)),
          ]),
          Slider(
            min:0,max:12,
            value:SliderValue.single(widget.player.crossfadeSeconds),
            onChanged:(v)=>_run(()=>widget.player.setCrossfade(v.value)),
          ),
          const SizedBox(height: 12),
          Text('Pipeline: ${widget.player.pipelineLabel}',
            style: TextStyle(fontSize: 12,
              color: Theme.of(context).colorScheme.mutedForeground)),
          const SizedBox(height:4),
          Text('Source: ${widget.player.sourceLabel}',
            style: TextStyle(fontSize: 12,
              color: Theme.of(context).colorScheme.mutedForeground)),
          if(widget.player.qualityLabel!=null)
            Text('Stream: ${widget.player.qualityLabel}',
              style: TextStyle(fontSize: 12,
                color: Theme.of(context).colorScheme.mutedForeground)),
          if(widget.player.streamQualityVerified)
            Text('Verified from the file header, not the audio output.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.mutedForeground)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.player,
    builder: (context, _) => ListView(
      padding: const EdgeInsets.only(bottom: 22),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 23, 12, 14),
          child: Row(children: [
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.listenTogether ? 'Listen Together' : 'Audio Output',
                  style: TextStyle(
                  fontSize: 22, letterSpacing: -.5, fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.foreground)),
                const SizedBox(height: 5),
                Text(widget.listenTogether ? 'Start or join an Orchid Jam'
                    : 'Choose where Orchid plays audio',
                  style: TextStyle(fontSize: 14,
                    color: Theme.of(context).colorScheme.mutedForeground)),
              ],
            )),
            if (!widget.listenTogether && OrchidConnect.active != null)
              Semantics(button: true, label: 'Refresh devices', child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _refreshDevices,
              child:Padding(padding:const EdgeInsets.all(13),
                child:Icon(LucideIcons.refreshCw,size:19,
                  color:_refreshing?Theme.of(context).colorScheme.mutedForeground:Theme.of(context).colorScheme.primary)),
            )),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.close,
              child: SheetCard(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Text('Done', style: TextStyle(
                  color: Theme.of(context).colorScheme.primary, fontSize: 17,
                  fontWeight: FontWeight.w600)),
              )),
            ),
          ]),
        ),
        if (!widget.listenTogether) _tile(LucideIcons.smartphone, 'This device',
          widget.player.player.playing?'Currently playing':'Ready to play',
          subtitleColor: Theme.of(context).colorScheme.primary,
          trailing: Icon(LucideIcons.volume2,
            color: Theme.of(context).colorScheme.primary, size: 20)),
        if(OrchidConnect.active!=null)
          _connectContent(OrchidConnect.active!)
        else _tile(LucideIcons.monitor,'Orchid Connect',
          'Waiting for a connection…'),
        if (!widget.listenTogether) ...[
        _section('AirPlay & Bluetooth'),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(children: [
              Expanded(child: _tile(
                LucideIcons.speaker, 'Speaker & TV',
                'AirPlay, Bluetooth & other devices')),
              const SizedBox(
                width: 54, height: 52,
                child: UiKitView(
                  viewType: 'orchid/airplay-route-picker'),
              ),
            ]),
          )
        else
          _tile(LucideIcons.speaker, 'Speaker & TV',
            'Open system audio & Bluetooth settings',
            onTap: _openSystemAudioSettings,
            trailing: Icon(LucideIcons.chevronRight,
              color: Theme.of(context).colorScheme.mutedForeground)),
        _section('Connected outputs'),
        _tile(LucideIcons.speaker,'Audio outputs',
          kIsWeb?'Select audio in your browser or operating system':
          defaultTargetPlatform==TargetPlatform.iOS
            ? 'AirPlay and Bluetooth use the native Speaker & TV picker'
            : 'Choose a connected speaker, DAC or audio output',
          onTap:()=>setState(()=>_networkExpanded=!_networkExpanded),
          trailing:Icon(_networkExpanded?LucideIcons.chevronDown:
            LucideIcons.chevronRight,color:Theme.of(context).colorScheme.mutedForeground)),
        if(_networkExpanded)Padding(
          padding:const EdgeInsets.fromLTRB(20,0,20,14),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            if(_outputsLoading)const Text('Searching system audio outputs…'),
            if(_outputError!=null)
              Text(_outputError!,style:const TextStyle(fontSize:12)),
            for(final output in _audioOutputs)
              _action(output.name,
                ()=>_run(()=>_selectOutput(output))),
            if(_audioOutputs.isEmpty&&!_outputsLoading)
              Text('No selectable native outputs found. AirPlay/Bluetooth routes may be managed by your operating system.',
                style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.mutedForeground)),
            _action('Refresh audio outputs',_loadOutputs),
          ]),
        ),
        const SizedBox(height: 8),
        _tile(LucideIcons.audioLines, 'Audio Pipeline',
          widget.player.pipelineLabel == 'Untouched'
            ? 'Equalizer, spatial stereo and crossfade' : widget.player.pipelineLabel,
          onTap: () => setState(() => _pipeline = !_pipeline),
          trailing: Icon(_pipeline ? LucideIcons.chevronDown
              : LucideIcons.chevronRight,
              color: Theme.of(context).colorScheme.mutedForeground)),
        if (_pipeline) _pipelineControls(),
        ],
        if (_message != null) Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_message!, style: TextStyle(
            color: OrchidStyle.destructive(context), fontSize: 12)),
        ),
      ],
    ),
  );
}
