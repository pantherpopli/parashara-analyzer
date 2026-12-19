from uuid import uuid4, uuid5

import pytest
from pydantic import ValidationError

from app.schemas.document_verification import VerifiedText, VerifiedValue
from app.schemas.source_fields import FieldSelection, KundaliSource


def test_only_selected_verified_text_is_projected():
    doc = uuid4()
    row = VerifiedValue(
        candidate_id=uuid5(doc, "generic_text:page:3"), source_document_id=doc,
        source_page_number=3, decision_id=uuid4(), version=2, status="corrected",
        value="Label:  Synthetic  ",
    )
    snapshot = VerifiedText(document_id=doc, verified=(row,))
    span = FieldSelection(field="planet", candidate_id=row.candidate_id,
                          decision_id=row.decision_id, start=7, end=len(row.value))
    result = KundaliSource.from_verified(snapshot, (span,))
    field, = result.fields
    assert field.value == " Synthetic  "
    assert (field.page, field.version, field.review) == (3, 2, "corrected")
    assert KundaliSource.from_verified(snapshot, ()).fields == ()
    for change in ({"end": 100}, {"end": 7}, {"end": 8}, {"decision_id": uuid4()}):
        with pytest.raises(ValueError):
            KundaliSource.from_verified(snapshot, (span.model_copy(update=change),))
    with pytest.raises(ValueError):
        KundaliSource.from_verified(VerifiedText(document_id=uuid4(), verified=(row,)), (span,))
    with pytest.raises(ValidationError):
        FieldSelection(**span.model_dump(), value="unverified")
