import contextlib
import io
import os
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from gentefit_odoo import cli
from gentefit_odoo.sync_service import ImportSummary


class CliTests(unittest.TestCase):
    def test_missing_configuration_returns_1(self):
        error = io.StringIO()
        with patch.dict(os.environ, {}, clear=True), contextlib.redirect_stderr(error):
            codigo = cli.main(["probar-conexion"])
        self.assertEqual(codigo, 1)
        self.assertIn("Falta la variable", error.getvalue())

    def test_import_with_failures_returns_2(self):
        entorno = {"GENTEFIT_ODOO_URL": "http://x", "GENTEFIT_ODOO_API_KEY": "k"}
        resumen = ImportSummary(total=1, failed=1, errors=["Cliente GenteFit 1: fallo"])
        lote_falso = SimpleNamespace(header=SimpleNamespace(batch_id="LOTE-1"))
        salida = io.StringIO()
        with patch.dict(os.environ, entorno, clear=True), \
                patch.object(cli, "parse_batch_file", return_value=lote_falso), \
                patch.object(cli, "import_gentefit_batch", return_value=resumen), \
                contextlib.redirect_stdout(salida):
            codigo = cli.main(["importar", "cualquiera.xml"])
        self.assertEqual(codigo, 2)
        self.assertIn("detalleErrores", salida.getvalue())

    def test_invalid_xml_returns_1(self):
        entorno = {"GENTEFIT_ODOO_URL": "http://x", "GENTEFIT_ODOO_API_KEY": "k"}
        error = io.StringIO()
        with patch.dict(os.environ, entorno, clear=True), contextlib.redirect_stderr(error):
            codigo = cli.main(["importar", "/ruta/que/no/existe.xml"])
        self.assertEqual(codigo, 1)
        self.assertIn("ERROR", error.getvalue())


if __name__ == "__main__":
    unittest.main()
