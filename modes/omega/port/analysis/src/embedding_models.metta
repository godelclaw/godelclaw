; Port status of src/embedding_models.py (modes/omega/port/src/embedding_models.metta).

(OmegaPoint "src/embedding_models.py" "embedding_model" model-choice
  "The configured model, stripped, when it is not empty; else the provider's default by case-folded name; else OpenAI's."
  (Test "tests/unit/omega_port_small.metta" embedding-models-match-upstream))
(PortStatus "src/embedding_models.py" "embedding_model" (Ported "embedding_models.embedding_model"))
