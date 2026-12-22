param([string]$App = "$PSScriptRoot\..\RiotSwitch.ps1")
$ErrorActionPreference = 'Stop'
$t = [IO.File]::ReadAllText($App, [Text.Encoding]::UTF8)
$cs = [regex]::Match($t, "(?s)\`$relayCs = @'\r?\n(.*?)\r?\n'@").Groups[1].Value
$test = @'
public static class RelayTest
{
    static TcpListener srv; static SslStream sIn; static readonly StringBuilder up = new StringBuilder(), down = new StringBuilder();
    static X509Certificate2 pfx; static int ko;
    static readonly Encoding U = new UTF8Encoding(false);
    const string Me = "<presence id='p1'><show>chat</show><status></status><games><valorant><st>chat</st><p>SECRET</p></valorant></games></presence>";
    const string Bot = "5b7e2c41-9d3a-4f6e-8c12-7a0e4d9b3f61@eu1.pvp.net";
    static void Check(string n, bool ok) { if (!ok) ko++; Console.WriteLine((ok ? "OK  " : "KO  ") + n); }
    static string Up() { lock (up) return U.GetString(Encoding.GetEncoding(28591).GetBytes(up.ToString())); }
    static string Down() { lock (down) return U.GetString(Encoding.GetEncoding(28591).GetBytes(down.ToString())); }
    static void Clear() { Thread.Sleep(150); lock (up) up.Clear(); lock (down) down.Clear(); }
    static void Pump(SslStream s, StringBuilder sb) { new Thread(() => { var b = new byte[16384]; int n; try { while ((n = s.Read(b, 0, b.Length)) > 0) lock (sb) sb.Append(Encoding.GetEncoding(28591).GetString(b, 0, n)); } catch { } }) { IsBackground = true }.Start(); }
    static bool Wait(Func<bool> f) { for (var i = 0; i < 60; i++) { if (f()) return true; Thread.Sleep(50); } return false; }
    static int Count(string s, string w) { return (s.Length - s.Replace(w, "").Length) / w.Length; }
    static TcpClient tc;
    static SslStream Connect()
    {
        sIn = null;
        new Thread(() => { try { var c = srv.AcceptTcpClient(); var s = new SslStream(c.GetStream(), false); s.AuthenticateAsServer(pfx, false, SslProtocols.Tls12, false); sIn = s; Pump(s, up); } catch { } }) { IsBackground = true }.Start();
        tc = new TcpClient("127.0.0.1", RsOffline.ChatPort); tc.NoDelay = true;
        var cl = new SslStream(tc.GetStream(), false, (a, b, c, d) => true); cl.AuthenticateAsClient("chat-local.ethone.dev");
        Pump(cl, down); Wait(() => sIn != null); return cl;
    }
    static void W(SslStream s, string t) { var b = U.GetBytes(t); s.Write(b, 0, b.Length); s.Flush(); }
    static void Roster() { W(sIn, "<iq type='result' id='r'><query xmlns='jabber:iq:riotgames:roster'><item jid='ami@eu1.pvp.net'><id name='Zoé'/></item>"); Thread.Sleep(80); W(sIn, "<item jid='ami2@eu1.pvp.net'/></query></iq>"); }
    static string Msg(string to, string body) { return "<message to='" + to + "' type='chat'><body>" + body + "</body></message>"; }

    public static int Run(string path, string pass, string dir)
    {
        pfx = RsOffline.LoadPfx(path, pass);
        srv = new TcpListener(IPAddress.Loopback, 0); srv.Start();
        RsOffline.LocalHost = "chat-local.ethone.dev"; RsOffline.OffFile = Path.Combine(dir, "off"); RsOffline.LogPath = Path.Combine(dir, "log");
        RsOffline.GreetMs = 500; RsOffline.Status = "offline";
        RsOffline.Start(pfx); RsOffline.RealHost = "chat-local.ethone.dev"; RsOffline.RealPort = ((IPEndPoint)srv.LocalEndpoint).Port;

        var c = Connect();
        W(c, "<?xml version='1.0'?><stream:stream to='eu1.pvp.net' xmlns:stream='http://etherx.jabber.org/streams'>");
        Check("entête de connexion transmise", Wait(() => Up().EndsWith("streams'>")));
        Clear(); W(c, " "); Check("signal de maintien transmis", Wait(() => Up() == " "));
        Clear(); Roster();
        Check("liste d'amis intacte + Ethone", Wait(() => Down().Contains("ami2@") && Down().Contains("Zoé") && Down().Contains(Bot)));
        Check("rien inséré au milieu de la liste", Down().IndexOf("<presence") > Down().IndexOf("</iq>"));
        Check("message d'accueil hors ligne, une fois", Wait(() => Down().Contains("Hors ligne. Écris")) && Count(Down(), "<body>") == 1);

        Clear(); W(c, Me);
        Check("statut masqué", Wait(() => Up().Contains("<show>offline</show>")) && !Up().Contains("SECRET") && !Up().Contains(">chat<"));
        Clear(); foreach (var ch in U.GetBytes(Me)) { c.WriteByte(ch); c.Flush(); }
        Check("statut coupé octet par octet : masqué", Wait(() => Up().Contains("</presence>")) && Up().Contains("<show>offline</show>") && !Up().Contains("SECRET") && !Up().Contains(">chat<"));
        Clear(); W(c, Me.Replace("SECRET", new string('A', 70000) + "SECRET"));
        Check("statut géant (70 Ko) : masqué", Wait(() => Up().Contains("</presence>")) && Up().Contains("<show>offline</show>") && !Up().Contains("AAAA"));
        Clear(); W(c, "<presence id='p2'><games><valorant><p>SECRET</p></valorant></games></presence>");
        Check("statut sans indication : masqué", Wait(() => Up().Contains("</presence>") || Up().Contains("/>")) && Up().Contains("<show>offline</show>") && !Up().Contains("SECRET"));
        Clear(); W(c, "<presence id='p3'><show>chat</show><x y=\"1\"><z:q/></x><games><valorant>SECRET</valorant></games></presence>");
        Check("statut illisible : masqué quand même", Wait(() => Up().Contains("</presence>")) && Up().Contains("<show>offline</show>") && !Up().Contains("SECRET"));

        W(c, Me); Clear();
        var party = "<presence to='groupe@ares-parties.eu1.pvp.net/x' id='m1'><x xmlns='muc'/><show>chat</show></presence>";
        W(c, party); Check("entrée dans un groupe non modifiée", Wait(() => Up().Contains(party)));
        Clear(); RsOffline.SetStatus("chat");
        Check("en ligne après un groupe : vrai statut renvoyé", Wait(() => Up().Contains("SECRET")) && !Up().Contains("ares-parties"));
        Thread.Sleep(700); Check("aucun message d'Ethone en passant en ligne", !Down().Contains("<body>"));
        W(c, party); Clear(); RsOffline.SetStatus("offline");
        Check("hors ligne après un groupe : bien caché", Wait(() => Up().Contains("<show>offline</show>")) && !Up().Contains("SECRET") && !Up().Contains("ares-parties"));
        Check("un seul message hors ligne", Wait(() => Down().Contains("Hors ligne")) && Count(Down(), "<body>") == 1);

        Clear(); W(c, Msg("ami@eu1.pvp.net", "salut é 🎮") + Msg(Bot, "on") + Me + Msg("ami2@eu1.pvp.net", "gg"));
        Check("messages aux amis gardés, Ethone jamais envoyé à Riot", Wait(() => Up().Contains("gg")) && Up().Contains("salut é 🎮") && !Up().Contains(Bot));
        Check("commande « on » comprise", RsOffline.Status == "chat" && !File.Exists(RsOffline.OffFile));
        foreach (var p in new[] { "OFF|offline", " Hors-ligne |offline", "En Ligne|chat", "invisible|offline", "visible|chat", "mobile|mobile", "online|chat", "offline|offline" })
        { var k = p.Split('|'); W(c, Msg(Bot, k[0])); Check("commande « " + k[0] + " » -> " + k[1], Wait(() => RsOffline.Status == k[1])); }
        Clear(); W(c, Msg(Bot, "n'importe &lt;quoi&gt;")); Check("message inconnu : aide, statut inchangé", Wait(() => Down().Contains("« on », « off » ou « mobile »")) && RsOffline.Status == "offline");
        RsOffline.SetStatus("mobile"); Check("mobile retenu dans le fichier", File.ReadAllText(RsOffline.OffFile) == "mobile");

        RsOffline.SetStatus("chat"); Clear();
        var raw = "<message from='ami@eu1.pvp.net' type='chat'><body>coucou é 🎮 &lt;3</body></message>"; W(sIn, raw);
        Check("message d'un ami reçu tel quel", Wait(() => Down() == raw));
        Clear(); W(c, Me); Check("en ligne : statut non modifié", Wait(() => Up() == Me));

        Clear(); for (var i = 0; i < 20; i++) RsOffline.SetStatus(i % 2 == 0 ? "offline" : "chat");
        Check("20 clics rapides : fini en ligne, 10 messages", Wait(() => Count(Down(), "Hors ligne. ") == 10) && RsOffline.Status == "chat" && Wait(() => Up().LastIndexOf("<show>chat") > Up().LastIndexOf("<show>offline")));

        RsOffline.SetStatus("offline"); tc.Close(); Thread.Sleep(200); Clear();
        c = Connect(); Roster(); Thread.Sleep(900);
        Check("coupure réseau : pas de message en double", Down().Contains(Bot) && !Down().Contains("<body>"));
        Clear(); W(c, Me); Check("après coupure : toujours masqué", Wait(() => Up().Contains("<show>offline</show>")) && !Up().Contains("SECRET"));
        var ok = true; tc.Close(); try { RsOffline.SetStatus("chat"); RsOffline.SetStatus("offline"); } catch { ok = false; } Check("changer de statut pendant une coupure : pas de plantage", ok);

        RsOffline.Status = "chat"; RsOffline.Start(pfx); Clear(); c = Connect(); Roster(); Thread.Sleep(900);
        Check("démarré en ligne : aucun message", !Down().Contains("<body>"));
        RsOffline.SetStatus("offline"); RsOffline.SetStatus("chat"); RsOffline.Stop(); RsOffline.Stop();
        Check("arrêt du relais propre", !RsOffline.Running);
        return ko;
    }
}
'@
Add-Type -TypeDefinition ($cs + "`r`n" + $test) -ReferencedAssemblies System.Web.Extensions, System.Xml, System.Xml.Linq, System.Core, System.Security
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$dir = "$env:TEMP\rs-relay-$PID"; New-Item -ItemType Directory -Force $dir | Out-Null
try { "Echecs : $([RelayTest]::Run("$env:USERPROFILE\.riotswitch\chat.pfx", 'riotswitch', $dir))" }
finally { Get-Content "$dir\log" -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match 'erreur' }; Remove-Item $dir -Recurse -Force }
