using Microsoft.AspNetCore.Mvc;
using Oracle.ManagedDataAccess.Client;
using OssmmasoftVerticalSlice.ContextDB;
using OssmmasoftVerticalSlice.Helpers;
using System.Data;

namespace OssmmasoftVerticalSlice.Features.BienesMunicipales;

public record BmReporteIcpResponse(
    int CodigoIcp, int Ano, string UnidadTrabajo,
    int TotalMovimientos, int BienesUbicados, int BienesVigentes);

[ApiController]
[Route("api/BmReportes")]
public class BmReportesIcpController(ConnectionDB connectionDB, IConfiguration config) : ControllerBase
{
    [HttpGet("Icp")]
    public async Task<IActionResult> GetIcp()
    {
        if (!BmDb.TryGetEmpresa(config, out var empresa, out var error))
            return Ok(BmDb.InvalidList<BmReporteIcpResponse>(error));

        using var cn = connectionDB.GetBmConnection();
        var openError = await BmDb.TryOpenAsync(cn, "BM");
        if (openError is not null) return Ok(BmDb.InvalidList<BmReporteIcpResponse>(openError));

        using var cmd = BmDb.StoredProcedure("BM.SP_BM_REP_ICP_LST", cn);
        cmd.Parameters.Add("p_CodigoEmpresa", OracleDbType.Int32).Value = empresa;
        cmd.Parameters.Add("p_ResultSet", OracleDbType.RefCursor, ParameterDirection.Output);
        try
        {
            return Ok(await BmDb.ExecuteListAsync(cmd, reader => new BmReporteIcpResponse(
                reader.SafeGetInt32("CODIGO_ICP"), reader.SafeGetInt32("ANO"),
                reader.SafeGetString("UNIDAD_TRABAJO"), reader.SafeGetInt32("TOTAL_MOVIMIENTOS"),
                reader.SafeGetInt32("BIENES_UBICADOS"), reader.SafeGetInt32("BIENES_VIGENTES"))));
        }
        catch (Exception ex)
        {
            return Ok(BmDb.InvalidList<BmReporteIcpResponse>($"Error tecnico: {ex.Message}"));
        }
    }
}
