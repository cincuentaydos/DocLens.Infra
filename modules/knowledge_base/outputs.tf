output "knowledge_base_id" {
  value = aws_bedrockagent_knowledge_base.documents.id
}

output "knowledge_base_arn" {
  value = aws_bedrockagent_knowledge_base.documents.arn
}

output "data_source_id" {
  description = "Consumed by DocLens.Backend's sync_worker Lambda (StartIngestionJob/GetIngestionJob need both this and knowledge_base_id)."
  value       = aws_bedrockagent_data_source.documents.data_source_id
}
