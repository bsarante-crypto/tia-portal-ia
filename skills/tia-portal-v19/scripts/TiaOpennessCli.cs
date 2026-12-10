using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Principal;
using System.Text;
using System.Web.Script.Serialization;
using System.Xml.Linq;
using Siemens.Engineering;
using Siemens.Engineering.Cax;
using Siemens.Engineering.Compiler;
using Siemens.Engineering.HW;
using Siemens.Engineering.HW.Features;
using Siemens.Engineering.SW;
using Siemens.Engineering.SW.Blocks;
using Siemens.Engineering.SW.ExternalSources;
using Siemens.Engineering.SW.Tags;
using Siemens.Engineering.SW.Types;

namespace TiaOpennessCliApp
{
    public static class Bootstrap
    {
        public static string PublicApiDir = @"C:\Program Files\Siemens\Automation\Portal V19\PublicAPI\V19";

        [STAThread]
        public static int Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;
            string envApi = Environment.GetEnvironmentVariable("TIA_OPENNESS_API_DIR");
            if (!string.IsNullOrWhiteSpace(envApi) && Directory.Exists(envApi))
            {
                PublicApiDir = envApi;
            }
            else if (!File.Exists(Path.Combine(PublicApiDir, "Siemens.Engineering.dll")))
            {
                try
                {
                    using (var key = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Siemens\Automation\Openness\19.0\PublicAPI\19.0.0.0"))
                    {
                        if (key != null)
                        {
                            string dllPath = Convert.ToString(key.GetValue("Siemens.Engineering"));
                            if (!string.IsNullOrWhiteSpace(dllPath) && File.Exists(dllPath))
                            {
                                PublicApiDir = Path.GetDirectoryName(dllPath);
                            }
                        }
                    }
                }
                catch { }
            }

            AppDomain.CurrentDomain.AssemblyResolve += ResolveOpennessAssembly;

            try
            {
                return Runner.Execute(args);
            }
            catch (TargetInvocationException tie)
            {
                Exception real = tie.InnerException ?? tie;
                PrintError(real);
                return 1;
            }
            catch (Exception ex)
            {
                PrintError(ex);
                return 1;
            }
        }

        private static Assembly ResolveOpennessAssembly(object sender, ResolveEventArgs args)
        {
            string simpleName = new AssemblyName(args.Name).Name;
            if (!simpleName.StartsWith("Siemens.Engineering", StringComparison.OrdinalIgnoreCase))
                return null;

            string candidate = Path.Combine(PublicApiDir, simpleName + ".dll");
            if (File.Exists(candidate))
                return Assembly.LoadFrom(candidate);

            return null;
        }

        private static void PrintError(Exception ex)
        {
            var ser = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
            var err = new Dictionary<string, object>
            {
                { "ok", false },
                { "errorType", ex.GetType().FullName },
                { "message", ex.Message },
                { "innerMessage", ex.InnerException != null ? ex.InnerException.Message : null },
                { "stackTrace", ex.StackTrace }
            };
            Console.WriteLine(ser.Serialize(err));
        }
    }

    public static class Runner
    {
        private static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };

        public static int Execute(string[] args)
        {
            if (args == null || args.Length == 0 || args[0] == "--help" || args[0] == "-h")
            {
                PrintUsage();
                return 0;
            }

            string cmd = args[0].ToLowerInvariant();
            var opts = ParseArgs(args.Skip(1).ToArray());

            switch (cmd)
            {
                case "status":
                    return CmdStatus();
                case "create-project":
                    return CmdCreateProject(opts);
                case "inspect":
                    return CmdInspect(opts);
                case "add-cpu":
                    return CmdAddCpu(opts);
                case "add-module":
                    return CmdAddModule(opts);
                case "add-io-device":
                    return CmdAddIoDevice(opts);
                case "cax-export":
                    return CmdCaxExport(opts);
                case "cax-import":
                    return CmdCaxImport(opts);
                case "list-tags":
                    return CmdListTags(opts);
                case "sync-tags":
                    return CmdSyncTags(opts);
                case "import-source":
                    return CmdImportSource(opts);
                case "import-xml":
                    return CmdImportXml(opts);
                case "export-xml":
                    return CmdExportXml(opts);
                case "compile":
                    return CmdCompile(opts);
                default:
                    throw new ArgumentException("Comando desconhecido: " + cmd + ". Use --help para listar os comandos.");
            }
        }

        private static void PrintUsage()
        {
            Console.WriteLine(@"TiaOpennessCli - Automacao TIA Portal V19 para Agentes de IA
Comandos disponiveis:
  status
  create-project --dir <pasta> --name <NomeProjeto> [--ui]
  inspect        --project <caminho.ap19>
  add-cpu        --project <caminho.ap19> --mlfb ""OrderNumber:6ES7 215-1AG40-0XB0/V4.6"" --name PLC_1 [--ip 192.168.0.1] [--mask 255.255.255.0] [--subnet PN_IE_1] [--save]
  add-module     --project <caminho.ap19> --device PLC_1 --mlfb ""OrderNumber:..."" --name DI_1 --slot 2 [--in-addr 8] [--out-addr 8] [--save]
  add-io-device  --project <caminho.ap19> --mlfb ""OrderNumber:..."" --name ET200SP_1 --controller PLC_1 [--subnet PN_IE_1] [--ip 192.168.0.10] [--save]
  cax-export     --project <caminho.ap19> --out <hardware.aml>
  cax-import     --project <caminho.ap19> --in <hardware.aml> [--mode RetainTiaDevice|MoveToParkingLot|OverwriteTiaDevice] [--save]
  list-tags      --project <caminho.ap19> [--device PLC_1] [--table ""Default tag table""]
  sync-tags      --project <caminho.ap19> [--device PLC_1] --json <tags.json> [--allow-uncommented] [--save]
  import-source  --project <caminho.ap19> [--device PLC_1] --file <codigo.scl|.db|.udt> [--allow-uncommented] [--save]
  import-xml     --project <caminho.ap19> [--device PLC_1] --file <bloco.xml> [--group Pasta] [--allow-uncommented] [--save]
  export-xml     --project <caminho.ap19> [--device PLC_1] (--block <NomeBloco> | --udt <NomeUdt>) --out <saida.xml>
  compile        --project <caminho.ap19> [--device PLC_1] [--save]");
        }

        private static Dictionary<string, string> ParseArgs(string[] args)
        {
            var dict = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < args.Length; i++)
            {
                string a = args[i];
                if (a.StartsWith("--"))
                {
                    string key = a.Substring(2);
                    if (i + 1 < args.Length && !args[i + 1].StartsWith("--"))
                    {
                        dict[key] = args[i + 1];
                        i++;
                    }
                    else
                    {
                        dict[key] = "true";
                    }
                }
            }
            return dict;
        }

        private static string RequireOpt(Dictionary<string, string> opts, string key)
        {
            string val;
            if (!opts.TryGetValue(key, out val) || string.IsNullOrWhiteSpace(val))
                throw new ArgumentException("Parametro obrigatorio ausente: --" + key);
            return val;
        }

        private static bool HasFlag(Dictionary<string, string> opts, string key)
        {
            string val;
            return opts.TryGetValue(key, out val) && !string.Equals(val, "false", StringComparison.OrdinalIgnoreCase);
        }

        private sealed class SessionHandle : IDisposable
        {
            public TiaPortal Portal;
            public Project Project;
            public bool AttachedToExisting;

            public void Dispose()
            {
                if (Portal != null)
                {
                    try { Portal.Dispose(); } catch { }
                }
            }
        }

        private static SessionHandle OpenOrAttachProject(string projectPath, bool preferUi)
        {
            string fullPath = Path.GetFullPath(projectPath);
            if (!File.Exists(fullPath))
                throw new FileNotFoundException("Arquivo .ap19 nao encontrado: " + fullPath);

            foreach (TiaPortalProcess proc in TiaPortal.GetProcesses())
            {
                if (proc.ProjectPath != null &&
                    string.Equals(Path.GetFullPath(proc.ProjectPath.FullName), fullPath, StringComparison.OrdinalIgnoreCase))
                {
                    TiaPortal attached = proc.Attach();
                    Project prj = attached.Projects.FirstOrDefault(p =>
                        string.Equals(Path.GetFullPath(p.Path.FullName), fullPath, StringComparison.OrdinalIgnoreCase))
                        ?? attached.Projects.FirstOrDefault();

                    if (prj != null)
                    {
                        return new SessionHandle { Portal = attached, Project = prj, AttachedToExisting = true };
                    }
                    attached.Dispose();
                }
            }

            // Also check if there is an open UI portal with 0 projects open and preferUi is true
            if (preferUi)
            {
                foreach (TiaPortalProcess proc in TiaPortal.GetProcesses())
                {
                    if (proc.ProjectPath == null && proc.Mode == TiaPortalMode.WithUserInterface)
                    {
                        TiaPortal attached = proc.Attach();
                        Project opened = attached.Projects.Open(new FileInfo(fullPath));
                        return new SessionHandle { Portal = attached, Project = opened, AttachedToExisting = true };
                    }
                }
            }

            TiaPortal portal = new TiaPortal(preferUi ? TiaPortalMode.WithUserInterface : TiaPortalMode.WithoutUserInterface);
            Project project = portal.Projects.Open(new FileInfo(fullPath));
            return new SessionHandle { Portal = portal, Project = project, AttachedToExisting = false };
        }

        private static int CmdStatus()
        {
            bool inOpennessGroup = false;
            try
            {
                WindowsIdentity id = WindowsIdentity.GetCurrent();
                WindowsPrincipal principal = new WindowsPrincipal(id);
                inOpennessGroup = principal.IsInRole("Siemens TIA Openness");
            }
            catch { }

            var processes = new List<Dictionary<string, object>>();
            foreach (TiaPortalProcess p in TiaPortal.GetProcesses())
            {
                processes.Add(new Dictionary<string, object>
                {
                    { "pid", p.Id },
                    { "mode", p.Mode.ToString() },
                    { "projectPath", p.ProjectPath != null ? p.ProjectPath.FullName : null }
                });
            }

            var outObj = new Dictionary<string, object>
            {
                { "ok", true },
                { "publicApiDir", Bootstrap.PublicApiDir },
                { "engineeringDllFound", File.Exists(Path.Combine(Bootstrap.PublicApiDir, "Siemens.Engineering.dll")) },
                { "userInSiemensTiaOpennessGroup", inOpennessGroup },
                { "currentUser", Environment.UserName },
                { "runningTiaProcesses", processes }
            };
            Console.WriteLine(Json.Serialize(outObj));
            return 0;
        }

        private static int CmdCreateProject(Dictionary<string, string> opts)
        {
            string dir = Path.GetFullPath(RequireOpt(opts, "dir"));
            string name = RequireOpt(opts, "name");
            bool ui = HasFlag(opts, "ui");

            if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);

            using (TiaPortal portal = new TiaPortal(ui ? TiaPortalMode.WithUserInterface : TiaPortalMode.WithoutUserInterface))
            {
                Project prj = portal.Projects.Create(new DirectoryInfo(dir), name);
                EnsurePortugueseLanguageIfAvailable(prj);
                prj.Save();
                var res = new Dictionary<string, object>
                {
                    { "ok", true },
                    { "projectPath", prj.Path.FullName },
                    { "activeLanguages", GetActiveLanguageCodes(prj) }
                };
                if (!ui) prj.Close();
                Console.WriteLine(Json.Serialize(res));
            }
            return 0;
        }

        private static int CmdInspect(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                var devicesList = new List<Dictionary<string, object>>();

                foreach (Device dev in prj.Devices)
                {
                    var itemsList = new List<Dictionary<string, object>>();
                    CollectDeviceItems(dev.DeviceItems, itemsList);

                    PlcSoftware sw = FindPlcSoftware(dev);
                    Dictionary<string, object> swInfo = null;
                    if (sw != null)
                    {
                        var blocks = new List<Dictionary<string, object>>();
                        CollectBlocks(sw.BlockGroup, "", blocks);

                        var tagTables = sw.TagTableGroup.TagTables.Select(t => new Dictionary<string, object>
                        {
                            { "name", t.Name },
                            { "isDefault", t.IsDefault },
                            { "tagCount", t.Tags.Count },
                            { "constantCount", t.UserConstants.Count }
                        }).ToList();

                        var udts = sw.TypeGroup.Types.Select(u => u.Name).ToList();

                        swInfo = new Dictionary<string, object>
                        {
                            { "name", sw.Name },
                            { "blocks", blocks },
                            { "tagTables", tagTables },
                            { "udts", udts }
                        };
                    }

                    devicesList.Add(new Dictionary<string, object>
                    {
                        { "name", dev.Name },
                        { "typeIdentifier", SafeGetString(() => dev.TypeIdentifier) },
                        { "items", itemsList },
                        { "plcSoftware", swInfo }
                    });
                }

                var subnets = prj.Subnets.Select(s => new Dictionary<string, object>
                {
                    { "name", s.Name },
                    { "typeIdentifier", SafeGetString(() => s.TypeIdentifier) }
                }).ToList();

                var result = new Dictionary<string, object>
                {
                    { "ok", true },
                    { "attachedToOpenUi", session.AttachedToExisting },
                    { "projectName", prj.Name },
                    { "projectPath", prj.Path.FullName },
                    { "activeLanguages", GetActiveLanguageCodes(prj) },
                    { "subnets", subnets },
                    { "devices", devicesList }
                };

                if (!session.AttachedToExisting) prj.Close();
                Console.WriteLine(Json.Serialize(result));
            }
            return 0;
        }

        private static void CollectDeviceItems(DeviceItemComposition items, List<Dictionary<string, object>> acc)
        {
            foreach (DeviceItem di in items)
            {
                var addrs = new List<Dictionary<string, object>>();
                try
                {
                    foreach (Address a in di.Addresses)
                    {
                        addrs.Add(new Dictionary<string, object>
                        {
                            { "ioType", a.IoType.ToString() },
                            { "startAddress", a.StartAddress },
                            { "length", a.Length }
                        });
                    }
                }
                catch { }

                string ip = null;
                string mask = null;
                try
                {
                    NetworkInterface net = di.GetService<NetworkInterface>();
                    if (net != null && net.Nodes.Count > 0)
                    {
                        ip = Convert.ToString(net.Nodes[0].GetAttribute("Address"));
                        mask = Convert.ToString(net.Nodes[0].GetAttribute("SubnetMask"));
                    }
                }
                catch { }

                acc.Add(new Dictionary<string, object>
                {
                    { "name", di.Name },
                    { "positionNumber", di.PositionNumber },
                    { "typeIdentifier", SafeGetString(() => di.TypeIdentifier) },
                    { "classification", di.Classification.ToString() },
                    { "ipAddress", ip },
                    { "subnetMask", mask },
                    { "addresses", addrs }
                });

                if (di.DeviceItems != null && di.DeviceItems.Count > 0)
                {
                    CollectDeviceItems(di.DeviceItems, acc);
                }
            }
        }

        private static void CollectBlocks(PlcBlockGroup group, string prefix, List<Dictionary<string, object>> acc)
        {
            foreach (PlcBlock b in group.Blocks)
            {
                acc.Add(new Dictionary<string, object>
                {
                    { "group", prefix },
                    { "name", b.Name },
                    { "number", b.Number },
                    { "type", b.GetType().Name },
                    { "language", b.ProgrammingLanguage.ToString() },
                    { "isConsistent", b.IsConsistent }
                });
            }
            foreach (PlcBlockUserGroup sub in group.Groups)
            {
                string next = string.IsNullOrEmpty(prefix) ? sub.Name : (prefix + "/" + sub.Name);
                CollectBlocks(sub, next, acc);
            }
        }

        private static int CmdAddCpu(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string mlfb = NormalizeOrderNumber(RequireOpt(opts, "mlfb"));
            string name = RequireOpt(opts, "name");
            string ip = opts.ContainsKey("ip") ? opts["ip"] : null;
            string mask = opts.ContainsKey("mask") ? opts["mask"] : null;
            string subnetName = opts.ContainsKey("subnet") ? opts["subnet"] : null;

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                EnsurePortugueseLanguageIfAvailable(prj);

                Device dev = prj.Devices.CreateWithItem(mlfb, name, name);
                NetworkInterface net = FindProfinetInterface(dev);
                string configuredIp = null;

                if (net != null && net.Nodes.Count > 0)
                {
                    Node node = net.Nodes[0];
                    if (!string.IsNullOrWhiteSpace(subnetName))
                    {
                        Subnet sub = prj.Subnets.Find(subnetName) ?? node.CreateAndConnectToSubnet(subnetName);
                        if (node.ConnectedSubnet == null)
                            node.ConnectToSubnet(sub);

                        if (net.IoControllers.Count > 0 && net.IoControllers[0].IoSystem == null)
                        {
                            net.IoControllers[0].CreateIoSystem(name + "_PROFINET_IO");
                        }
                    }
                    if (!string.IsNullOrWhiteSpace(ip))
                    {
                        node.SetAttribute("Address", ip);
                    }
                    if (!string.IsNullOrWhiteSpace(mask))
                    {
                        node.SetAttribute("SubnetMask", mask);
                    }
                    configuredIp = SafeGetString(() => Convert.ToString(node.GetAttribute("Address")));
                }

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "device", dev.Name },
                    { "mlfb", mlfb },
                    { "ipAddress", configuredIp }
                }));
            }
            return 0;
        }

        private static int CmdAddModule(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = RequireOpt(opts, "device");
            string mlfb = NormalizeOrderNumber(RequireOpt(opts, "mlfb"));
            string modName = RequireOpt(opts, "name");
            int slot = int.Parse(RequireOpt(opts, "slot"), CultureInfo.InvariantCulture);

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                Device dev = FindDevice(prj, deviceName);

                DeviceItem container = FindPluggableContainer(dev, mlfb, modName, slot);
                if (container == null)
                {
                    throw new InvalidOperationException(
                        string.Format("Nao foi possivel espetar '{0}' no slot {1} do dispositivo '{2}' (CanPlugNew retornou falso em todos os containers).", mlfb, slot, deviceName));
                }

                DeviceItem plugged = container.PlugNew(mlfb, modName, slot);

                if (opts.ContainsKey("in-addr"))
                {
                    int inStart = int.Parse(opts["in-addr"], CultureInfo.InvariantCulture);
                    SetStartAddress(plugged, AddressIoType.Input, inStart);
                }
                if (opts.ContainsKey("out-addr"))
                {
                    int outStart = int.Parse(opts["out-addr"], CultureInfo.InvariantCulture);
                    SetStartAddress(plugged, AddressIoType.Output, outStart);
                }

                var addrs = new List<Dictionary<string, object>>();
                CollectDeviceItems(new[] { plugged }, addrs);

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "device", deviceName },
                    { "module", plugged.Name },
                    { "slot", plugged.PositionNumber },
                    { "details", addrs }
                }));
            }
            return 0;
        }

        private static void CollectDeviceItems(IEnumerable<DeviceItem> items, List<Dictionary<string, object>> acc)
        {
            foreach (DeviceItem di in items)
            {
                var addrs = new List<Dictionary<string, object>>();
                try
                {
                    foreach (Address a in di.Addresses)
                    {
                        addrs.Add(new Dictionary<string, object>
                        {
                            { "ioType", a.IoType.ToString() },
                            { "startAddress", a.StartAddress },
                            { "length", a.Length }
                        });
                    }
                }
                catch { }
                acc.Add(new Dictionary<string, object>
                {
                    { "name", di.Name },
                    { "slot", di.PositionNumber },
                    { "addresses", addrs }
                });
                if (di.DeviceItems != null && di.DeviceItems.Count > 0)
                    CollectDeviceItems(di.DeviceItems.Cast<DeviceItem>(), acc);
            }
        }

        private static void SetStartAddress(DeviceItem item, AddressIoType ioType, int startAddr)
        {
            foreach (Address a in item.Addresses)
            {
                if (a.IoType == ioType)
                {
                    a.StartAddress = startAddr;
                    return;
                }
            }
            foreach (DeviceItem sub in item.DeviceItems)
            {
                SetStartAddress(sub, ioType, startAddr);
            }
        }

        private static int CmdAddIoDevice(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string mlfb = NormalizeOrderNumber(RequireOpt(opts, "mlfb"));
            string ioName = RequireOpt(opts, "name");
            string controllerName = RequireOpt(opts, "controller");
            string subnetName = opts.ContainsKey("subnet") ? opts["subnet"] : "PN_IE_1";
            string ip = opts.ContainsKey("ip") ? opts["ip"] : null;

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                Device ctrlDev = FindDevice(prj, controllerName);
                NetworkInterface ctrlNet = FindProfinetInterface(ctrlDev);
                if (ctrlNet == null || ctrlNet.Nodes.Count == 0)
                    throw new InvalidOperationException("Interface PROFINET nao encontrada no controlador " + controllerName);

                Node ctrlNode = ctrlNet.Nodes[0];
                Subnet subnet = ctrlNode.ConnectedSubnet ?? prj.Subnets.Find(subnetName) ?? ctrlNode.CreateAndConnectToSubnet(subnetName);
                if (ctrlNode.ConnectedSubnet == null)
                    ctrlNode.ConnectToSubnet(subnet);

                IoSystem ioSys = ctrlNet.IoControllers[0].IoSystem ?? ctrlNet.IoControllers[0].CreateIoSystem(controllerName + "_PROFINET_IO");

                Device ioDev = prj.Devices.CreateWithItem(mlfb, ioName, ioName);
                NetworkInterface ioNet = FindProfinetInterface(ioDev);
                if (ioNet != null && ioNet.Nodes.Count > 0)
                {
                    ioNet.Nodes[0].ConnectToSubnet(subnet);
                    if (ioNet.IoConnectors.Count > 0)
                        ioNet.IoConnectors[0].ConnectToIoSystem(ioSys);
                    if (!string.IsNullOrWhiteSpace(ip))
                        ioNet.Nodes[0].SetAttribute("Address", ip);
                }

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "ioDevice", ioDev.Name },
                    { "connectedController", controllerName },
                    { "subnet", subnet.Name },
                    { "ipAddress", ip }
                }));
            }
            return 0;
        }

        private static int CmdCaxExport(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string outAml = Path.GetFullPath(RequireOpt(opts, "out"));
            string logPath = Path.ChangeExtension(outAml, ".export.log");

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                CaxProvider cax = prj.GetService<CaxProvider>();
                if (cax == null)
                    throw new InvalidOperationException("Servico CaxProvider nao disponivel neste projeto.");

                if (File.Exists(outAml)) File.Delete(outAml);
                bool ok = cax.Export(prj, new FileInfo(outAml), new FileInfo(logPath));

                if (!session.AttachedToExisting) prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", ok },
                    { "amlFile", outAml },
                    { "logFile", logPath }
                }));
            }
            return 0;
        }

        private static int CmdCaxImport(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string inAml = Path.GetFullPath(RequireOpt(opts, "in"));
            string modeStr = opts.ContainsKey("mode") ? opts["mode"] : "RetainTiaDevice";
            string logPath = Path.ChangeExtension(inAml, ".import.log");

            CaxImportOptions importOpt = (CaxImportOptions)Enum.Parse(typeof(CaxImportOptions), modeStr, true);

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                CaxProvider cax = prj.GetService<CaxProvider>();
                if (cax == null)
                    throw new InvalidOperationException("Servico CaxProvider nao disponivel neste projeto.");

                bool ok = cax.Import(new FileInfo(inAml), new FileInfo(logPath), importOpt);

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", ok },
                    { "amlFile", inAml },
                    { "mode", importOpt.ToString() },
                    { "logFile", logPath }
                }));
            }
            return 0;
        }

        private static int CmdListTags(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = opts.ContainsKey("device") ? opts["device"] : null;
            string tableFilter = opts.ContainsKey("table") ? opts["table"] : null;

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                PlcSoftware sw = RequirePlcSoftware(prj, deviceName);
                var tablesOut = new List<Dictionary<string, object>>();

                foreach (PlcTagTable tb in sw.TagTableGroup.TagTables)
                {
                    if (!string.IsNullOrWhiteSpace(tableFilter) &&
                        !string.Equals(tb.Name, tableFilter, StringComparison.OrdinalIgnoreCase))
                        continue;

                    var tags = new List<Dictionary<string, object>>();
                    foreach (PlcTag t in tb.Tags)
                    {
                        tags.Add(new Dictionary<string, object>
                        {
                            { "name", t.Name },
                            { "dataType", t.DataTypeName },
                            { "address", t.LogicalAddress },
                            { "comment", ReadMultilingualText(t.Comment) }
                        });
                    }

                    var consts = new List<Dictionary<string, object>>();
                    foreach (PlcUserConstant c in tb.UserConstants)
                    {
                        consts.Add(new Dictionary<string, object>
                        {
                            { "name", c.Name },
                            { "dataType", c.DataTypeName },
                            { "value", c.Value },
                            { "comment", ReadMultilingualText(c.Comment) }
                        });
                    }

                    tablesOut.Add(new Dictionary<string, object>
                    {
                        { "tableName", tb.Name },
                        { "isDefault", tb.IsDefault },
                        { "tags", tags },
                        { "constants", consts }
                    });
                }

                if (!session.AttachedToExisting) prj.Close();
                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "tables", tablesOut }
                }));
            }
            return 0;
        }

        private static int CmdSyncTags(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = opts.ContainsKey("device") ? opts["device"] : null;
            string jsonFile = Path.GetFullPath(RequireOpt(opts, "json"));
            bool allowUncommented = HasFlag(opts, "allow-uncommented");

            var spec = Json.Deserialize<Dictionary<string, object>>(File.ReadAllText(jsonFile, Encoding.UTF8));
            string tableName = spec.ContainsKey("tableName") ? Convert.ToString(spec["tableName"]) : "Default tag table";

            var rawTags = spec.ContainsKey("tags") ? (System.Collections.ArrayList)spec["tags"] : new System.Collections.ArrayList();
            var rawConsts = spec.ContainsKey("constants") ? (System.Collections.ArrayList)spec["constants"] : new System.Collections.ArrayList();

            if (!allowUncommented)
            {
                foreach (Dictionary<string, object> t in rawTags)
                {
                    string c = t.ContainsKey("comment") ? Convert.ToString(t["comment"]) : "";
                    if (string.IsNullOrWhiteSpace(c))
                        throw new InvalidOperationException("REGRA DIDATICA VIOLADA: A tag '" + t["name"] + "' esta sem comentario ('comment'). Todas as tags devem ser comentadas!");
                }
                foreach (Dictionary<string, object> cItem in rawConsts)
                {
                    string c = cItem.ContainsKey("comment") ? Convert.ToString(cItem["comment"]) : "";
                    if (string.IsNullOrWhiteSpace(c))
                        throw new InvalidOperationException("REGRA DIDATICA VIOLADA: A constante '" + cItem["name"] + "' esta sem comentario ('comment').");
                }
            }

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                EnsurePortugueseLanguageIfAvailable(prj);
                PlcSoftware sw = RequirePlcSoftware(prj, deviceName);

                PlcTagTable table = sw.TagTableGroup.TagTables.Find(tableName);
                if (table == null)
                {
                    if (string.Equals(tableName, "Default tag table", StringComparison.OrdinalIgnoreCase))
                        table = sw.TagTableGroup.TagTables.FirstOrDefault(t => t.IsDefault) ?? sw.TagTableGroup.TagTables.Create(tableName);
                    else
                        table = sw.TagTableGroup.TagTables.Create(tableName);
                }

                int createdTags = 0, updatedTags = 0;
                foreach (Dictionary<string, object> t in rawTags)
                {
                    string tName = Convert.ToString(t["name"]);
                    string dType = Convert.ToString(t["dataType"]);
                    string addr = Convert.ToString(t["address"]);
                    string comment = t.ContainsKey("comment") ? Convert.ToString(t["comment"]) : "";

                    PlcTag existing = table.Tags.Find(tName);
                    if (existing == null)
                    {
                        existing = table.Tags.Create(tName, dType, addr);
                        createdTags++;
                    }
                    else
                    {
                        existing.DataTypeName = dType;
                        existing.LogicalAddress = addr;
                        updatedTags++;
                    }
                    SetMultilingualTextAllActive(prj, existing.Comment, comment);
                }

                int createdConsts = 0, updatedConsts = 0;
                foreach (Dictionary<string, object> cItem in rawConsts)
                {
                    string cName = Convert.ToString(cItem["name"]);
                    string dType = Convert.ToString(cItem["dataType"]);
                    string val = Convert.ToString(cItem["value"]);
                    string comment = cItem.ContainsKey("comment") ? Convert.ToString(cItem["comment"]) : "";

                    PlcUserConstant existing = table.UserConstants.Find(cName);
                    if (existing == null)
                    {
                        existing = table.UserConstants.Create(cName, dType, val);
                        createdConsts++;
                    }
                    else
                    {
                        existing.DataTypeName = dType;
                        existing.Value = val;
                        updatedConsts++;
                    }
                    SetMultilingualTextAllActive(prj, existing.Comment, comment);
                }

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "tableName", table.Name },
                    { "createdTags", createdTags },
                    { "updatedTags", updatedTags },
                    { "createdConstants", createdConsts },
                    { "updatedConstants", updatedConsts }
                }));
            }
            return 0;
        }

        private static int CmdImportSource(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = opts.ContainsKey("device") ? opts["device"] : null;
            string srcFile = Path.GetFullPath(RequireOpt(opts, "file"));
            bool allowUncommented = HasFlag(opts, "allow-uncommented");

            string srcText = File.ReadAllText(srcFile, Encoding.UTF8);
            if (!allowUncommented && !srcText.Contains("//") && !srcText.Contains("(*"))
            {
                throw new InvalidOperationException("REGRA DIDATICA VIOLADA: O arquivo fonte '" + Path.GetFileName(srcFile) + "' nao possui comentarios ('//' ou '(* ... *)'). Comente o bloco e todas as variaveis!");
            }

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                PlcSoftware sw = RequirePlcSoftware(prj, deviceName);

                string entryName = "AI_Src_" + Path.GetFileNameWithoutExtension(srcFile);
                PlcExternalSource old = sw.ExternalSourceGroup.ExternalSources.Find(entryName);
                if (old != null) old.Delete();

                PlcExternalSource ext = sw.ExternalSourceGroup.ExternalSources.CreateFromFile(entryName, srcFile);
                ext.GenerateBlocksFromSource();
                ext.Delete();

                if (HasFlag(opts, "save") || !session.AttachedToExisting)
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "sourceFile", srcFile }
                }));
            }
            return 0;
        }

        private static int CmdImportXml(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = opts.ContainsKey("device") ? opts["device"] : null;
            string xmlFile = Path.GetFullPath(RequireOpt(opts, "file"));
            string groupName = opts.ContainsKey("group") ? opts["group"] : null;
            bool allowUncommented = HasFlag(opts, "allow-uncommented");

            XDocument doc = XDocument.Load(xmlFile);
            if (!allowUncommented)
            {
                ValidateXmlComments(doc, xmlFile);
            }

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                EnsurePortugueseLanguageIfAvailable(prj);
                List<string> activeLangs = GetActiveLanguageCodes(prj);

                NormalizeXmlLanguages(doc, activeLangs);

                string tempXml = Path.Combine(Path.GetTempPath(), "tia_v19_norm_" + Guid.NewGuid().ToString("N") + ".xml");
                try
                {
                    using (var writer = new StreamWriter(tempXml, false, new UTF8Encoding(true)))
                    {
                        doc.Save(writer);
                    }

                    PlcSoftware sw = RequirePlcSoftware(prj, deviceName);
                    bool isUdt = doc.Root != null && doc.Root.Elements().Any(e => e.Name.LocalName.StartsWith("SW.Types."));
                    var importedNames = new List<string>();

                    if (isUdt)
                    {
                        var imported = sw.TypeGroup.Types.Import(new FileInfo(tempXml), ImportOptions.Override);
                        foreach (PlcType t in imported) importedNames.Add(t.Name);
                    }
                    else
                    {
                        PlcBlockGroup targetGroup = sw.BlockGroup;
                        if (!string.IsNullOrWhiteSpace(groupName))
                        {
                            PlcBlockUserGroup ug = sw.BlockGroup.Groups.Find(groupName) ?? sw.BlockGroup.Groups.Create(groupName);
                            targetGroup = ug;
                        }
                        var imported = targetGroup.Blocks.Import(new FileInfo(tempXml), ImportOptions.Override);
                        foreach (PlcBlock b in imported) importedNames.Add(b.Name);
                    }

                    if (HasFlag(opts, "save") || !session.AttachedToExisting)
                        prj.Save();
                    if (!session.AttachedToExisting)
                        prj.Close();

                    Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                    {
                        { "ok", true },
                        { "imported", importedNames },
                        { "synchronizedLanguages", activeLangs }
                    }));
                }
                finally
                {
                    if (File.Exists(tempXml))
                    {
                        try { File.Delete(tempXml); } catch { }
                    }
                }
            }
            return 0;
        }

        private static void ValidateXmlComments(XDocument doc, string fileLabel)
        {
            var warnings = new List<string>();

            // Check block comment/title
            XElement blockElem = doc.Root != null
                ? doc.Root.Elements().FirstOrDefault(e => e.Name.LocalName.StartsWith("SW.Blocks.") || e.Name.LocalName.StartsWith("SW.Types."))
                : null;
            if (blockElem == null) return;

            bool isInstanceDb = blockElem.Name.LocalName == "SW.Blocks.InstanceDB";
            if (!isInstanceDb)
            {
                bool hasBlockComment = blockElem
                    .Elements("ObjectList")
                    .Elements("MultilingualText")
                    .Where(m => (string)m.Attribute("CompositionName") == "Comment" || (string)m.Attribute("CompositionName") == "Title")
                    .Descendants()
                    .Any(x => x.Name.LocalName == "Text" && !string.IsNullOrWhiteSpace(x.Value));

                if (!hasBlockComment)
                    warnings.Add("O bloco principal nao possui Title/Comment explicando sua funcao.");

                // Check interface members (Input, Output, InOut, Static, Temp, Constant)
                var topSections = blockElem.Descendants().Where(e => e.Name.LocalName == "Section");
                foreach (XElement sec in topSections)
                {
                    string secName = (string)sec.Attribute("Name");
                    if (secName == "None" || secName == "Return" || secName == "Base") continue;
                    // Only validate direct interface members (not internal IEC_TIMER sub-members)
                    if (sec.Parent != null && sec.Parent.Parent != null && sec.Parent.Parent.Name.LocalName == "Member")
                        continue;

                    foreach (XElement mem in sec.Elements().Where(e => e.Name.LocalName == "Member"))
                    {
                        string mName = (string)mem.Attribute("Name");
                        // Skip standard OB system temp variables if any
                        if (blockElem.Name.LocalName == "SW.Blocks.OB" && secName == "Temp" &&
                            (mName == "Initial_Call" || mName == "Remanence" || mName.StartsWith("OB1_")))
                            continue;

                        bool hasMemComment = mem.Elements().Where(e => e.Name.LocalName == "Comment")
                            .Descendants().Any(t => t.Name.LocalName == "MultiLanguageText" && !string.IsNullOrWhiteSpace(t.Value));
                        if (!hasMemComment)
                            warnings.Add("Variavel '" + mName + "' (Section " + secName + ") esta sem <Comment>.");
                    }
                }

                // Check CompileUnits (Ladder/FBD Networks)
                int netIdx = 0;
                foreach (XElement cu in blockElem.Descendants("SW.Blocks.CompileUnit"))
                {
                    netIdx++;
                    bool hasNetDoc = cu.Elements("ObjectList").Elements("MultilingualText")
                        .Where(m => (string)m.Attribute("CompositionName") == "Title" || (string)m.Attribute("CompositionName") == "Comment")
                        .Descendants()
                        .Any(x => x.Name.LocalName == "Text" && !string.IsNullOrWhiteSpace(x.Value));
                    if (!hasNetDoc)
                        warnings.Add("Network " + netIdx + " esta sem Title/Comment explicando a logica.");
                }
            }

            if (warnings.Count > 0)
            {
                throw new InvalidOperationException(
                    "REGRA DIDATICA DE COMENTARIOS VIOLADA em '" + Path.GetFileName(fileLabel) + "': " +
                    string.Join(" | ", warnings));
            }
        }

        private static void NormalizeXmlLanguages(XDocument doc, List<string> activeLangs)
        {
            if (activeLangs == null || activeLangs.Count == 0) return;

            // 1. Interface/Part <Comment><MultiLanguageText Lang="...">texto</MultiLanguageText></Comment>
            foreach (XElement comment in doc.Descendants().Where(e => e.Name.LocalName == "Comment").ToList())
            {
                var mlTexts = comment.Elements().Where(e => e.Name.LocalName == "MultiLanguageText").ToList();
                if (mlTexts.Count == 0) continue;

                XNamespace ns = comment.Name.Namespace;
                string bestText = PickBestLanguageText(mlTexts.Select(e => new KeyValuePair<string, string>((string)e.Attribute("Lang"), e.Value)).ToList());
                var existingByLang = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (XElement m in mlTexts)
                {
                    string l = (string)m.Attribute("Lang");
                    if (!string.IsNullOrWhiteSpace(l) && !string.IsNullOrWhiteSpace(m.Value))
                        existingByLang[l] = m.Value;
                    m.Remove();
                }

                foreach (string lang in activeLangs)
                {
                    string txt = existingByLang.ContainsKey(lang) ? existingByLang[lang] : bestText;
                    comment.Add(new XElement(ns + "MultiLanguageText", new XAttribute("Lang", lang), txt ?? ""));
                }
            }

            // 2. Block/Network <MultilingualText CompositionName="Title|Comment"><ObjectList><MultilingualTextItem>...</MultilingualTextItem></ObjectList></MultilingualText>
            int syntheticId = 9000;
            foreach (XElement mlt in doc.Descendants("MultilingualText").ToList())
            {
                XElement objList = mlt.Element("ObjectList");
                if (objList == null) continue;

                var items = objList.Elements("MultilingualTextItem").ToList();
                if (items.Count == 0) continue;

                var pairs = new List<KeyValuePair<string, string>>();
                var byLang = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (XElement it in items)
                {
                    XElement attrList = it.Element("AttributeList");
                    string cult = attrList != null && attrList.Element("Culture") != null ? attrList.Element("Culture").Value : "";
                    string txt = attrList != null && attrList.Element("Text") != null ? attrList.Element("Text").Value : "";
                    pairs.Add(new KeyValuePair<string, string>(cult, txt));
                    if (!string.IsNullOrWhiteSpace(cult) && !string.IsNullOrWhiteSpace(txt))
                        byLang[cult] = txt;
                    it.Remove();
                }

                string best = PickBestLanguageText(pairs);
                foreach (string lang in activeLangs)
                {
                    syntheticId++;
                    string txt = byLang.ContainsKey(lang) ? byLang[lang] : best;
                    objList.Add(
                        new XElement("MultilingualTextItem",
                            new XAttribute("ID", syntheticId.ToString("X")),
                            new XAttribute("CompositionName", "Items"),
                            new XElement("AttributeList",
                                new XElement("Culture", lang),
                                new XElement("Text", txt ?? "")
                            )
                        )
                    );
                }
            }
        }

        private static string PickBestLanguageText(List<KeyValuePair<string, string>> entries)
        {
            foreach (string pref in new[] { "pt-BR", "pt-PT", "en-US" })
            {
                var hit = entries.FirstOrDefault(kv => string.Equals(kv.Key, pref, StringComparison.OrdinalIgnoreCase) && !string.IsNullOrWhiteSpace(kv.Value));
                if (!string.IsNullOrWhiteSpace(hit.Value)) return hit.Value;
            }
            var any = entries.FirstOrDefault(kv => !string.IsNullOrWhiteSpace(kv.Value));
            return any.Value ?? "";
        }

        private static int CmdExportXml(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceName = opts.ContainsKey("device") ? opts["device"] : null;
            string outXml = Path.GetFullPath(RequireOpt(opts, "out"));

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                PlcSoftware sw = RequirePlcSoftware(prj, deviceName);

                if (File.Exists(outXml)) File.Delete(outXml);

                if (opts.ContainsKey("udt"))
                {
                    string udtName = opts["udt"];
                    PlcType udt = sw.TypeGroup.Types.Find(udtName);
                    if (udt == null) throw new InvalidOperationException("UDT nao encontrada: " + udtName);
                    udt.Export(new FileInfo(outXml), ExportOptions.WithDefaults);
                }
                else
                {
                    string blockName = RequireOpt(opts, "block");
                    PlcBlock block = FindBlockRecursive(sw.BlockGroup, blockName);
                    if (block == null) throw new InvalidOperationException("Bloco nao encontrado: " + blockName);
                    block.Export(new FileInfo(outXml), ExportOptions.WithDefaults);
                }

                if (!session.AttachedToExisting) prj.Close();
                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", true },
                    { "exportedXml", outXml }
                }));
            }
            return 0;
        }

        private static PlcBlock FindBlockRecursive(PlcBlockGroup grp, string name)
        {
            PlcBlock b = grp.Blocks.Find(name);
            if (b != null) return b;
            foreach (PlcBlockUserGroup sub in grp.Groups)
            {
                b = FindBlockRecursive(sub, name);
                if (b != null) return b;
            }
            return null;
        }

        private static int CmdCompile(Dictionary<string, string> opts)
        {
            string projectPath = RequireOpt(opts, "project");
            string deviceFilter = opts.ContainsKey("device") ? opts["device"] : null;

            using (var session = OpenOrAttachProject(projectPath, false))
            {
                Project prj = session.Project;
                var reports = new List<Dictionary<string, object>>();
                int totalErrors = 0;
                int totalWarnings = 0;

                foreach (Device dev in prj.Devices)
                {
                    if (!string.IsNullOrWhiteSpace(deviceFilter) &&
                        !string.Equals(dev.Name, deviceFilter, StringComparison.OrdinalIgnoreCase))
                        continue;

                    // 1. Hardware compilation
                    ICompilable hwComp = dev.GetService<ICompilable>();
                    if (hwComp != null)
                    {
                        CompilerResult hwRes = hwComp.Compile();
                        totalErrors += hwRes.ErrorCount;
                        totalWarnings += hwRes.WarningCount;
                        var msgs = new List<Dictionary<string, object>>();
                        CollectCompilerMessages(hwRes.Messages, msgs);
                        reports.Add(new Dictionary<string, object>
                        {
                            { "target", dev.Name + " (Hardware)" },
                            { "state", hwRes.State.ToString() },
                            { "errors", hwRes.ErrorCount },
                            { "warnings", hwRes.WarningCount },
                            { "messages", msgs }
                        });
                    }

                    // 2. PLC Software compilation
                    PlcSoftware sw = FindPlcSoftware(dev);
                    if (sw != null)
                    {
                        ICompilable swComp = sw.GetService<ICompilable>();
                        if (swComp != null)
                        {
                            CompilerResult swRes = swComp.Compile();
                            totalErrors += swRes.ErrorCount;
                            totalWarnings += swRes.WarningCount;
                            var msgs = new List<Dictionary<string, object>>();
                            CollectCompilerMessages(swRes.Messages, msgs);
                            reports.Add(new Dictionary<string, object>
                            {
                                { "target", sw.Name + " (PlcSoftware)" },
                                { "state", swRes.State.ToString() },
                                { "errors", swRes.ErrorCount },
                                { "warnings", swRes.WarningCount },
                                { "messages", msgs }
                            });
                        }
                    }
                }

                if (HasFlag(opts, "save") || (!session.AttachedToExisting && totalErrors == 0))
                    prj.Save();
                if (!session.AttachedToExisting)
                    prj.Close();

                Console.WriteLine(Json.Serialize(new Dictionary<string, object>
                {
                    { "ok", totalErrors == 0 },
                    { "totalErrors", totalErrors },
                    { "totalWarnings", totalWarnings },
                    { "reports", reports }
                }));

                return totalErrors == 0 ? 0 : 2;
            }
        }

        private static void CollectCompilerMessages(CompilerResultMessageComposition messages, List<Dictionary<string, object>> acc)
        {
            if (messages == null) return;
            foreach (CompilerResultMessage m in messages)
            {
                if (!string.IsNullOrWhiteSpace(m.Description))
                {
                    acc.Add(new Dictionary<string, object>
                    {
                        { "state", m.State.ToString() },
                        { "path", m.Path },
                        { "description", m.Description }
                    });
                }
                if (m.Messages != null && m.Messages.Count > 0)
                    CollectCompilerMessages(m.Messages, acc);
            }
        }

        // --- Helpers ---

        private static string NormalizeOrderNumber(string mlfb)
        {
            string s = mlfb.Trim();
            if (!s.StartsWith("OrderNumber:", StringComparison.OrdinalIgnoreCase) &&
                !s.StartsWith("GSD:", StringComparison.OrdinalIgnoreCase))
            {
                return "OrderNumber:" + s;
            }
            return s;
        }

        private static Device FindDevice(Project prj, string deviceName)
        {
            Device d = prj.Devices.FirstOrDefault(x => string.Equals(x.Name, deviceName, StringComparison.OrdinalIgnoreCase));
            if (d == null)
            {
                // Also check if PLC name matches PlcSoftware.Name
                foreach (Device cand in prj.Devices)
                {
                    PlcSoftware sw = FindPlcSoftware(cand);
                    if (sw != null && string.Equals(sw.Name, deviceName, StringComparison.OrdinalIgnoreCase))
                        return cand;
                }
                throw new InvalidOperationException("Dispositivo nao encontrado no projeto: " + deviceName);
            }
            return d;
        }

        private static DeviceItem FindPluggableContainer(Device dev, string mlfb, string name, int slot)
        {
            foreach (DeviceItem di in dev.DeviceItems)
            {
                if (di.CanPlugNew(mlfb, name, slot)) return di;
                DeviceItem sub = FindPluggableContainerRecursive(di.DeviceItems, mlfb, name, slot);
                if (sub != null) return sub;
            }
            return null;
        }

        private static DeviceItem FindPluggableContainerRecursive(DeviceItemComposition items, string mlfb, string name, int slot)
        {
            foreach (DeviceItem di in items)
            {
                if (di.CanPlugNew(mlfb, name, slot)) return di;
                if (di.DeviceItems != null && di.DeviceItems.Count > 0)
                {
                    DeviceItem sub = FindPluggableContainerRecursive(di.DeviceItems, mlfb, name, slot);
                    if (sub != null) return sub;
                }
            }
            return null;
        }

        private static NetworkInterface FindProfinetInterface(Device dev)
        {
            return FindProfinetInterfaceRecursive(dev.DeviceItems);
        }

        private static NetworkInterface FindProfinetInterfaceRecursive(DeviceItemComposition items)
        {
            foreach (DeviceItem di in items)
            {
                NetworkInterface net = di.GetService<NetworkInterface>();
                if (net != null && net.Nodes != null && net.Nodes.Count > 0)
                    return net;
                if (di.DeviceItems != null && di.DeviceItems.Count > 0)
                {
                    NetworkInterface sub = FindProfinetInterfaceRecursive(di.DeviceItems);
                    if (sub != null) return sub;
                }
            }
            return null;
        }

        private static PlcSoftware FindPlcSoftware(Device dev)
        {
            return FindPlcSoftwareRecursive(dev.DeviceItems);
        }

        private static PlcSoftware FindPlcSoftwareRecursive(DeviceItemComposition items)
        {
            foreach (DeviceItem di in items)
            {
                SoftwareContainer sc = di.GetService<SoftwareContainer>();
                if (sc != null && sc.Software is PlcSoftware)
                    return (PlcSoftware)sc.Software;
                if (di.DeviceItems != null && di.DeviceItems.Count > 0)
                {
                    PlcSoftware sub = FindPlcSoftwareRecursive(di.DeviceItems);
                    if (sub != null) return sub;
                }
            }
            return null;
        }

        private static PlcSoftware RequirePlcSoftware(Project prj, string deviceName)
        {
            if (!string.IsNullOrWhiteSpace(deviceName))
            {
                Device d = FindDevice(prj, deviceName);
                PlcSoftware sw = FindPlcSoftware(d);
                if (sw == null) throw new InvalidOperationException("O dispositivo '" + deviceName + "' nao contem PlcSoftware.");
                return sw;
            }
            foreach (Device d in prj.Devices)
            {
                PlcSoftware sw = FindPlcSoftware(d);
                if (sw != null) return sw;
            }
            throw new InvalidOperationException("Nenhum CLP (PlcSoftware) encontrado no projeto.");
        }

        private static void EnsurePortugueseLanguageIfAvailable(Project prj)
        {
            try
            {
                Language ptBr = prj.LanguageSettings.Languages.Find(new CultureInfo("pt-BR"));
                if (ptBr != null && !prj.LanguageSettings.ActiveLanguages.Contains(ptBr))
                {
                    prj.LanguageSettings.ActiveLanguages.Add(ptBr);
                }
            }
            catch { }
        }

        private static List<string> GetActiveLanguageCodes(Project prj)
        {
            var list = new List<string>();
            foreach (Language l in prj.LanguageSettings.ActiveLanguages)
            {
                list.Add(l.Culture.Name);
            }
            return list;
        }

        private static string ReadMultilingualText(MultilingualText mlt)
        {
            if (mlt == null) return "";
            foreach (string pref in new[] { "pt-BR", "en-US" })
            {
                var hit = mlt.Items.FirstOrDefault(i =>
                    string.Equals(i.Language.Culture.Name, pref, StringComparison.OrdinalIgnoreCase) &&
                    !string.IsNullOrWhiteSpace(i.Text));
                if (hit != null) return hit.Text;
            }
            var any = mlt.Items.FirstOrDefault(i => !string.IsNullOrWhiteSpace(i.Text));
            return any != null ? any.Text : "";
        }

        private static void SetMultilingualTextAllActive(Project prj, MultilingualText mlt, string text)
        {
            if (mlt == null || string.IsNullOrWhiteSpace(text)) return;
            foreach (Language lang in prj.LanguageSettings.ActiveLanguages)
            {
                MultilingualTextItem item = mlt.Items.Find(lang);
                if (item != null) item.Text = text;
            }
        }

        private static string SafeGetString(Func<string> fn)
        {
            try { return fn(); } catch { return null; }
        }
    }
}
