import 'dart:convert';

String dayKey(DateTime d) => '${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
DateTime dateOnly(DateTime d)=>DateTime(d.year,d.month,d.day);
int dayDistance(DateTime a,DateTime b)=>DateTime.utc(b.year,b.month,b.day).difference(DateTime.utc(a.year,a.month,a.day)).inDays;
class Quest {
  String id,title,start,end,frequency,time,deadline,category;
  List<int> weekdays,months,monthDays;
  int interval,xp;
  bool required,medication;
  List<String> items;
  Quest({required this.id,required this.title,required this.start,this.end='',this.frequency='once',this.time='',this.deadline='',this.category='Personal',this.weekdays=const [],this.months=const [],this.monthDays=const [],this.interval=1,this.xp=25,this.required=true,this.medication=false,this.items=const []});
  bool due(DateTime d){final key=dayKey(d); if(key.compareTo(start)<0||(end.isNotEmpty&&key.compareTo(end)>0))return false; if(frequency=='once')return key==start; if(months.isNotEmpty&&!months.contains(d.month))return false; if(weekdays.isNotEmpty&&!weekdays.contains(d.weekday))return false; if(monthDays.isNotEmpty&&!monthDays.contains(d.day))return false; final n=dayDistance(DateTime.parse(start),d); return frequency!='interval'||n%interval==0;}
  Map<String,dynamic> toJson()=>{'id':id,'title':title,'start':start,'end':end,'frequency':frequency,'time':time,'deadline':deadline,'category':category,'weekdays':weekdays,'months':months,'monthDays':monthDays,'interval':interval,'xp':xp,'required':required,'medication':medication,'items':items};
  factory Quest.fromJson(Map<String,dynamic> j)=>Quest(id:j['id'],title:j['title'],start:j['start'],end:j['end']??'',frequency:j['frequency']??'once',time:j['time']??'',deadline:j['deadline']??'',category:j['category']??'Personal',weekdays:List<int>.from(j['weekdays']??[]),months:List<int>.from(j['months']??[]),monthDays:List<int>.from(j['monthDays']??[]),interval:j['interval']??1,xp:j['xp']??25,required:j['required']??true,medication:j['medication']??false,items:List<String>.from(j['items']??[]));
}
class Season {
  final DateTime start,end; final int number; final String name;
  Season(this.start,this.end,this.number,this.name);
  String get id=>'T${number.toString().padLeft(2,'0')}';
  String get year=>start.year==end.year?'${start.year}':'${start.year}–${end.year.toString().substring(2)}';
  factory Season.at(DateTime d){final y=d.month<3?d.year-1:d.year; final m=d.month<3||d.month==12?12:d.month<6?3:d.month<9?6:9; final start=DateTime(y,m,1); final n=(y-2026)*4+(m==12?1:m==3?-2:m==6?-1:0); return Season(start,DateTime(y,m+3,0),n, m==12?'Winter Ascension':m==3?'Spring Rebirth':m==6?'Solar Triumph':'Autumn Legacy');}
}
const ranks=['Bronce','Plata','Oro','Platino','Diamante','Maestro','Gran maestro','Élite','Leyenda'];
const thresholds=[1,10,20,30,40,50,65,80,100];
int rankIndex(int level){var r=0;for(var i=0;i<thresholds.length;i++){if(level>=thresholds[i])r=i;}return r;}
class Game {
 List<Quest> quests=[]; Map<String,Map<String,dynamic>> completions={}; Map<String,String> moved={}; Map<String,List<int>> checks={}; List<String> notes=[]; Set<String> passes={}; Set<String> claimed={}; String frame='default'; int spent=0;
 String key(Quest q,DateTime d)=>'${q.id}@${dayKey(d)}';
 List<Quest> due(DateTime d)=>quests.where((q)=> (q.due(d)&&!moved.containsKey(key(q,d)))||moved.entries.any((e)=>e.key.startsWith('${q.id}@')&&e.value==dayKey(d))).toList();
 bool done(Quest q,DateTime d)=>completions.containsKey(key(q,d));
 void toggle(Quest q,DateTime d){final k=key(q,d);if(done(q,d)){completions.remove(k);}else{completions[k]={'date':dayKey(d),'at':DateTime.now().toIso8601String(),'xp':q.xp};}}
 int xpBetween(DateTime a,DateTime b)=>completions.values.where((v)=>v['date'].compareTo(dayKey(a))>=0&&v['date'].compareTo(dayKey(b))<=0).fold(0,(s,v)=>s+(v['xp'] as int));
 int get xp=>completions.values.fold(0,(s,v)=>s+(v['xp'] as int));
 bool completeDay(DateTime d){final scheduled=quests.where((q)=>q.required&&(q.due(d)||due(d).contains(q))).toList();return scheduled.isNotEmpty&&scheduled.every((q)=>done(q,d));}
 bool rest(DateTime d)=>!quests.any((q)=>q.required&&(q.due(d)||due(d).contains(q)));
 int streak(DateTime now){var d=dateOnly(now);if(!completeDay(d))d=DateTime(d.year,d.month,d.day-1);var count=0;for(var i=0;i<3660;i++){if(completeDay(d)){count++;}else if(!rest(d)){break;}d=DateTime(d.year,d.month,d.day-1);if(quests.isEmpty||quests.every((q)=>dayKey(d).compareTo(q.start)<0))break;}return count;}
 Set<String> get completedDays=>completions.values.map((v)=>v['date'] as String).toSet().where((d)=>completeDay(DateTime.parse(d))).toSet();
 int get coins=>completedDays.length-spent;
 int get bestDay {final totals=<String,int>{};for(final v in completions.values){final d=v['date'] as String;totals[d]=(totals[d]??0)+(v['xp'] as int);}return totals.values.fold(0,(a,b)=>a>b?a:b);}
 String encode()=>jsonEncode({'quests':quests.map((q)=>q.toJson()).toList(),'completions':completions,'moved':moved,'checks':checks,'notes':notes,'passes':passes.toList(),'claimed':claimed.toList(),'spent':spent,'frame':frame});
 factory Game.decode(String s){final j=jsonDecode(s);final g=Game();g.quests=(j['quests'] as List).map((q)=>Quest.fromJson(Map<String,dynamic>.from(q))).toList();g.completions=(j['completions'] as Map).map((k,v)=>MapEntry(k.toString(),Map<String,dynamic>.from(v)));g.moved=Map<String,String>.from(j['moved']??{});g.checks=(j['checks'] as Map? ?? {}).map((k,v)=>MapEntry(k.toString(),List<int>.from(v)));g.notes=List<String>.from(j['notes']??[]);g.passes=Set<String>.from(j['passes']??[]);g.claimed=Set<String>.from(j['claimed']??[]);g.spent=j['spent']??0;g.frame=j['frame']??'default';return g;}
 Game();
}
