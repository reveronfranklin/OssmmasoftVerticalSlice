using System.Globalization;
using OssmmasoftVerticalSlice.Helpers;
using QuestPDF.Elements;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;

namespace OssmmasoftVerticalSlice.Features.ReportePreCompromiso;

public static class ReportePreCompromisoPdf
{
    private static readonly CultureInfo Cultura = CultureInfo.GetCultureInfo("es-VE");
    private static string M(decimal n) => n.ToString("N2", Cultura);
    public static byte[] Generate(IReadOnlyList<PrecompDocumento> documentos, ReportPrintContext impresion, IWebHostEnvironment? ambiente = null)
    {
        QuestPDF.Settings.License = LicenseType.Evaluation;
        var logoPath = Path.Combine(ambiente?.ContentRootPath ?? AppContext.BaseDirectory, "Assets", "Reports", "logoLeft.jpeg");
        if (!File.Exists(logoPath))
            logoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "Reports", "logoLeft.jpeg");
        var logo = File.ReadAllBytes(logoPath);
        return Document.Create(container =>
        {
            foreach (var d in documentos)
            {
                container.Page(page =>
                {
                    page.Size(PageSizes.Letter);
                    page.Margin(25);
                    page.DefaultTextStyle(s => s.FontSize(8));
                    page.Header().Column(c =>
                    {
                        c.Item().MinHeight(48).Row(r =>
                        {
                            r.ConstantItem(95).Height(44).AlignMiddle().Image(logo).FitArea();
                            r.RelativeItem().PaddingHorizontal(8).AlignMiddle().AlignCenter().Column(t =>
                            {
                                t.Item().Text(d.Entidad).SemiBold();
                                t.Item().Text("PRE-COMPROMISO PRESUPUESTARIO").Bold().FontSize(12);
                                t.Item().Text("SOLICITUD DE COMPROMISO");
                            });
                            // Equilibra el espacio del logo para centrar el titulo en la pagina.
                            r.ConstantItem(95).Height(44);
                        });
                        c.Item().PaddingTop(5).Text($"N° {d.NumeroSolicitud}  |  Fecha: {d.FechaSolicitud:dd/MM/yyyy}  |  Estado: {d.Estado}").Bold();
                        c.Item().Text($"Solicitante: {d.Solicitante}");
                        c.Item().Text($"Proveedor: {d.Proveedor}");
                    });
                    page.Content().PaddingTop(8).Column(c =>
                    {
                        c.Spacing(8);
                        c.Item().Text("MOTIVO: " + d.Motivo);
                        if(d.PoamPendiente)
                            c.Item().Border(1).Padding(5).Text("AVISO: Esta solicitud tiene POAM asociado. La informacion de proyectos y metas no se incluye en esta entrega; la fuente de metas esta pendiente de aclaracion.").FontSize(8);
                        c.Item().Text("DETALLES DEL PRE-COMPROMISO").Bold();
                        if (d.Lineas.Count == 0) c.Item().Text("Sin renglones de detalle.");
                        else c.Item().Dynamic(new DetallePorPagina(d.Lineas));
                        c.Item().Text("IMPUTACIONES Y FINANCIAMIENTO").Bold();
                        c.Item().Table(t =>
                        {
                            t.ColumnsDefinition(x => { x.RelativeColumn(2); x.RelativeColumn(2); x.RelativeColumn(3); x.RelativeColumn(); });
                            t.Header(h => { foreach (var n in new[]{"SE-PR-SP-PY-AC","GR.PA.GE.ES.SE.EX","Financiado por","Monto"}) h.Cell().Element(Celda).Text(n).Bold(); });
                            foreach(var i in d.Imputaciones)
                            {
                                t.Cell().Element(Celda).Text(i.Icp + "\n" + i.DenominacionIcp);
                                t.Cell().Element(Celda).Text(i.Puc + "\n" + i.DenominacionPuc);
                                t.Cell().Element(Celda).Text(i.Financiado);
                                t.Cell().Element(Celda).AlignRight().Text(M(i.Monto));
                            }
                        });
                        if(d.Poam.Count>0)
                        {
                            c.Item().Text("POAM").Bold();
                            foreach(var p in d.Poam)
                                c.Item().Text($"{p.Icp} / META: {p.Meta} ({p.Cantidad.ToString(Cultura)}) PROYECTO: {p.Proyecto}");
                        }
                        c.Item().EnsureSpace(100).Column(s =>
                        {
                            s.Item().AlignRight().Text("TOTAL GENERAL: " + M(d.TotalGeneral)).Bold();
                            s.Item().PaddingTop(12).Row(r =>
                            {
                                r.RelativeItem().Text("DIRECCION DE PLANIFICACION Y PRESUPUESTO\n\nFirma: __________________________");
                                r.RelativeItem().Text(d.FirmaEfectiva==1 ? "DIRECCION DE RECURSOS HUMANOS\n\nFirma: __________________________" : "DIRECCION DE ADMINISTRACION\n\nFirma: __________________________");
                            });
                            s.Item().PaddingTop(12).Text($"Solicitante: {d.UsuarioCreador}  C.I.: {d.CedulaCreador}\nFirma: __________________________");
                        });
                    });
                    page.Footer().Column(c =>
                    {
                        c.Item().Text("Forma: ADM_PRE_COMPROMISOS").FontSize(6);
                        c.Item().Element(x => ReportPdfFooter.Build(x,impresion,6));
                    });
                });
            }
        }).GeneratePdf();
    }
    private static IContainer Celda(IContainer c) => c.BorderBottom(.4f).BorderColor(Colors.Grey.Lighten2).Padding(3);

    // Measure actual rendered text, rather than assuming a fixed row count per page.
    // Long descriptions are split into display segments; the amount is counted once.
    private sealed record Segmento(string Texto, PrecompLinea Linea, bool Importe);
    private readonly record struct DetalleEstado(int Mostrados);
    private sealed class DetallePorPagina : IDynamicComponent<DetalleEstado>
    {
        private readonly List<Segmento> segmentos=[];
        public DetalleEstado State { get; set; }
        public DetallePorPagina(IEnumerable<PrecompLinea> lineas)
        {
            foreach(var l in lineas)
            {
                var texto=l.Material.Length==0 ? " " : l.Material;
                for(var start=0;start<texto.Length;start+=180)
                    segmentos.Add(new(texto.Substring(start,Math.Min(180,texto.Length-start)),l,start==0));
            }
        }
        public DynamicComponentComposeResult Compose(DynamicContext context)
        {
            var inicio=State.Mostrados;
            var fin=inicio;
            IDynamicElement? contenido=null;
            while(fin<segmentos.Count)
            {
                var propuesta=segmentos.GetRange(inicio,fin-inicio+1);
                var medido=context.CreateElement(c => Tabla(c.Width(context.AvailableSize.Width),propuesta));
                if(medido.Size.Height>context.AvailableSize.Height + Size.Epsilon) break;
                contenido=medido;
                fin++;
            }
            if(contenido is null)
                return new DynamicComponentComposeResult { Content=context.CreateElement(_ => { }), HasMoreContent=true };
            State=new(fin);
            return new DynamicComponentComposeResult { Content=contenido,HasMoreContent=fin<segmentos.Count };
        }
        private static void Tabla(IContainer c,List<Segmento> filas)
        {
            c.Column(col =>
            {
                col.Item().Table(t =>
                {
                    t.ColumnsDefinition(x => { x.ConstantColumn(55);x.RelativeColumn();x.ConstantColumn(85);x.ConstantColumn(85); });
                    t.Header(h => { foreach(var n in new[]{"Cantidad","Materiales / servicios","Precio unitario","Precio total"}) h.Cell().Element(Celda).Text(n).Bold(); });
                    foreach(var f in filas)
                    {
                        t.Cell().Element(Celda).AlignRight().Text(f.Importe ? f.Linea.Cantidad.ToString(Cultura) : "");
                        t.Cell().Element(Celda).Text(f.Texto);
                        t.Cell().Element(Celda).AlignRight().Text(f.Importe ? M(f.Linea.PrecioConIva) : "");
                        t.Cell().Element(Celda).AlignRight().Text(f.Importe ? M(f.Linea.Total) : "");
                    }
                });
                col.Item().PaddingTop(4).AlignRight().Text("TOTAL POR PAGINA: " + M(filas.Where(f=>f.Importe).Sum(f=>f.Linea.Total))).Bold();
            });
        }
    }
}
