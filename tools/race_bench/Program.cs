// Compares settings of the computer drivers over many short races (ADR-260). From the repository root:
//   dotnet run -c Release --project tools/race_bench -- brands_hatch,silverstone 2 90 50/50/50 100/0/10
// circuits, races on each, seconds, then aggression/patience/clean per line of the result.
using System.Globalization; using Mx5.Sim; using Mx5.Sim.Model; using Mx5.Sim.Parameters; using Mx5.Sim.Race; using Mx5.Sim.Road;
string R=Environment.CurrentDirectory+"/";
var tracks=args[0].Split(','); int seeds=int.Parse(args[1]); double secs=double.Parse(args[2]);
var spec=CarSpec.LoadDefault(R); var set=SimSettings.LoadDefault(R);
RaceLine LineOf(string id){var p=R+$"track/geometry/uk_{id}.csv";var rows=File.ReadLines(p).Where(l=>l.Length>0&&(char.IsDigit(l[0])||l[0]=='-')).Select(l=>l.Split(',').Select(t=>double.Parse(t,CultureInfo.InvariantCulture)).ToArray()).ToArray();double[] C(int k)=>rows.Select(r=>r[k]).ToArray();return new RaceLine(C(1),C(2),C(3),C(4),C(5),null);}
foreach(var cfg in args.Skip(3)){ var jobs=tracks.SelectMany(t=>Enumerable.Range(0,seeds).Select(s=>(t,s))).ToArray();
 double[] tot=new double[7]; var lk=new object(); var sw=System.Diagnostics.Stopwatch.StartNew();
 Parallel.ForEach(jobs,new ParallelOptions{MaxDegreeOfParallelism=4},j=>{ var line=LineOf(j.t); var road=RoadSurface.Load(R+$"track/geometry/uk_{j.t}.csv");
  var f=new RaceField(line,50,1.0/240,j.s+1); var rnd=new Random(j.s);
  for(int k=0;k<12;k++){ var v=new Vehicle(spec,set,240,4){AutoClutch=true,Ground=road}; var d=new RaceDriver(v,line,0.86+0.04*k/11.0+0.01*rnd.NextDouble()){GapS=0.35}; Cfg.Set(d,cfg);
   f.Entries.Add(new RaceEntry{Name=""+k,Driver=d}); }
  f.ToGrid(); int n=12; var ahead=new bool[n,n]; var since=new double[n,n]; double off=0,hard=0; int passes=0; bool init=false; double[] hw=new double[n];
  while(f.TimeS<secs){ f.Step(); if(f.RestartDue)f.Restart(); if(f.TimeS<0)continue;
   for(int a=0;a<n;a++){var e=f.Entries[a]; var d=e.Driver; if(Math.Max(d.Off-line.HalfL[d.Index],-d.Off-line.HalfR[d.Index])>0.9)off+=1/240.0; if(e.HitAtS==f.TimeS&&f.LastHitMs>2.5&&f.TimeS-hw[a]>1){hard++;hw[a]=f.TimeS;}}
   if(f.TimeS>15){ for(int a=0;a<n;a++)for(int b=0;b<n;b++){ if(a==b)continue; bool now=f.Entries[a].Distance>f.Entries[b].Distance; if(!init){ahead[a,b]=now;continue;} if(now!=ahead[a,b]){since[a,b]+=1/240.0;if(since[a,b]>3){ahead[a,b]=now;since[a,b]=0;if(now)passes++;}}else since[a,b]=0;} init=true; } }
  lock(lk){tot[0]+=passes;tot[1]+=f.Entries.Sum(e=>e.Contacts)/2.0;tot[2]+=hard/2;tot[3]+=off;tot[4]+=f.Restarts;tot[5]+=f.Entries.Average(e=>e.Distance)/line.LengthM/jobs.Length;tot[6]+=f.Reds;} });
 Console.WriteLine($"{cfg,-26} passes {tot[0],4} contacts {tot[1],5} hard {tot[2],5} off {tot[3],6:0.0}s rescues {tot[4]} reds {tot[6]} laps {tot[5]:0.000}  [{sw.Elapsed.TotalSeconds:0}s]"); }
static class Cfg{ public static void Set(RaceDriver d,string c){
 var p=c.Split('/').Select(x=>double.Parse(x)/100).ToArray(); d.Style=new DriverStyle(p[0],p[1],p[2]);
}}
