import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../services/orchid_account.dart';
import '../widgets/orchid_style.dart';

/// A chat shell for the future AI DJ. The backend currently returns "...".
class AiDjScreen extends StatefulWidget {
  final OrchidAccount account;
  const AiDjScreen({super.key,required this.account});

  @override
  State<AiDjScreen> createState()=>_AiDjScreenState();
}

class _AiDjScreenState extends State<AiDjScreen> {
  final _input=TextEditingController();
  final _scroll=ScrollController();
  final List<({String text,bool fromUser})> _messages=[];
  bool _sending=false;
  bool _thinking=false;
  String? _error;

  @override
  void dispose(){
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom(){
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted&&_scroll.hasClients){
        _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration:const Duration(milliseconds:250),curve:Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    if(_sending)return;
    final message=_input.text.trim();
    if(message.isEmpty)return;
    if(message.length>4000){
      setState(()=>_error='Messages must be at most 4000 characters.');
      return;
    }
    _input.clear();
    setState((){
      _error=null;
      _sending=true;
      _thinking=true;
      _messages.add((text:message,fromUser:true));
    });
    _scrollToBottom();

    // The backend still returns a plain "..." response. Simulate a small
    // thinking delay and stream its characters locally until SSE is available.
    final thinkingDelay=Future<void>.delayed(const Duration(milliseconds:1100));
    try{
      final answer=await widget.account.sendAiDjMessage(message);
      await thinkingDelay;
      if(!mounted)return;
      setState((){
        _thinking=false;
        _messages.add((text:'',fromUser:false));
      });
      final replyIndex=_messages.length-1;
      _scrollToBottom();
      for(var i=0;i<answer.length;i++){
        await Future<void>.delayed(const Duration(milliseconds:230));
        if(!mounted)return;
        setState((){
          _messages[replyIndex]=(text:answer.substring(0,i+1),fromUser:false);
        });
        _scrollToBottom();
      }
    }catch(e){
      if(!mounted)return;
      setState((){
        _thinking=false;
        _error=e.toString().replaceFirst('Exception: ','');
      });
    }finally{
      if(mounted) {
        setState((){
          _sending=false;
          _thinking=false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context)=>Padding(
    padding:EdgeInsets.fromLTRB(20,
      20 + MediaQuery.paddingOf(context).top, 20,
      20 + (MediaQuery.viewInsetsOf(context).bottom > 0
        ? 0 : OrchidStyle.iosDockClearance(context))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const OrchidHero(
        eyebrow:'Made for You',
        title:'AI DJ',
        description:'Chat with your music companion.',
        icon:LucideIcons.bot,
      ),
      const SizedBox(height:12),
      const Text('Preview mode: the DJ currently replies with “...”.').small().muted(),
      const SizedBox(height:14),
      Expanded(child:OrchidGlassPanel(
        radius:18,
        child:_messages.isEmpty
          ?Center(child:Padding(
            padding:const EdgeInsets.all(24),
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              Icon(LucideIcons.messageCircle,size:34,color:Theme.of(context).colorScheme.primary),
              const SizedBox(height:12),
              const Text('Start a conversation').large().semiBold(),
              const SizedBox(height:6),
              const Text('Ask for music, share a mood, or just say hello.').muted(),
            ]),
          ))
          :ListView.builder(
            controller:_scroll,
            padding:const EdgeInsets.all(16),
            itemCount:_messages.length+(_thinking?1:0),
            itemBuilder:(context,index){
              final pending=index==_messages.length;
              final item=pending?(text:'Thinking…',fromUser:false):_messages[index];
              return Padding(
                padding:const EdgeInsets.only(bottom:12),
                child:ChatBubble(
                  alignment:item.fromUser?AxisAlignment.right:AxisAlignment.left,
                  color:item.fromUser ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.background,
                  child:pending ? Text(item.text).muted() : Text(item.text,
                    style:TextStyle(color:item.fromUser ? Theme.of(context).colorScheme.primaryForeground
                      : Theme.of(context).colorScheme.foreground)),
                ),
              );
            },
          ),
      )),
      if(_error!=null)...[
        const SizedBox(height:8),
        Text(_error!).small(),
      ],
      const SizedBox(height:12),
      Row(children:[
        Expanded(child:TextField(
          controller:_input,
          placeholder:const Text('Message AI DJ...'),
          enabled:!_sending,
        )),
        const SizedBox(width:10),
        OrchidAdaptiveControls.button(prominent: true, 
          onPressed:_sending?null:_send,
          child:const Icon(LucideIcons.send,size:19),
        ),
      ]),
    ]),
  );
}
