import unittest
import uuid
from datetime import datetime, timezone

from gentefit_odoo.odoo_client import OdooApiError
from gentefit_odoo.sync_service import import_gentefit_batch
from gentefit_odoo.xml_contract import Batch, BatchHeader, ClientRecord, external_key


class ClienteConFallo:
    """Falla al buscar el cliente 2; el resto se crea con normalidad."""

    def __init__(self):
        self.created = []

    def find_partner_by_external_key(self, key):
        if key == external_key(2):
            raise OdooApiError("Odoo respondió HTTP 500: fallo")
        return [{"id": 9, "is_company": False}] if key in self.created else []

    def create_partner(self, values):
        self.created.append(values["ref"])

    def update_partner(self, partner_id, values):
        pass


def lote(*ids):
    clientes = [
        ClientRecord(id_gentefit=i, external_key=external_key(i), name="Ana", surname="López")
        for i in ids
    ]
    cabecera = BatchHeader(
        batch_id=str(uuid.uuid4()), batch_name=None, related_batch_id=None,
        generated_at_utc=datetime.now(timezone.utc), origin="GENTEFIT",
        destination="ODOO", direction="GENTEFIT_A_ODOO", data_type="CLIENTES",
        record_count=len(clientes),
    )
    return Batch(header=cabecera, clients=clientes)


class ImportErrorTests(unittest.TestCase):
    def test_one_failure_does_not_stop_the_rest(self):
        resumen = import_gentefit_batch(ClienteConFallo(), lote(1, 2, 3))
        self.assertEqual(resumen.total, 3)
        self.assertEqual(resumen.created, 2)
        self.assertEqual(resumen.failed, 1)
        self.assertIn("Cliente GenteFit 2", resumen.errors[0])

    def test_rejects_batch_with_wrong_direction(self):
        invertido = lote(1)
        invertido = Batch(
            header=BatchHeader(**{**invertido.header.__dict__, "direction": "ODOO_A_GENTEFIT"}),
            clients=invertido.clients,
        )
        with self.assertRaises(ValueError):
            import_gentefit_batch(ClienteConFallo(), invertido)


if __name__ == "__main__":
    unittest.main()
