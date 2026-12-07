using QuestPDF.Fluent;
using QuestPDF.Helpers;

namespace OssmmasoftVerticalSlice.Helpers;

public static class ReportPdfEstadoOrden
{
    public const string TextoOrdenAnulada = "ORDEN ANULADA";
    private const string StatusAnulada = "AN";

    public static bool EsOrdenAnulada(string? status)
    {
        return string.Equals(status?.Trim(), StatusAnulada, StringComparison.OrdinalIgnoreCase);
    }

    public static void BuildOrdenAnuladaSiAplica(ColumnDescriptor column, string? status)
    {
        if (!EsOrdenAnulada(status))
        {
            return;
        }

        column.Item()
            .PaddingTop(8)
            .AlignCenter()
            .Text(TextoOrdenAnulada)
            .Bold()
            .FontColor(Colors.Red.Darken2)
            .FontSize(16);
    }
}
