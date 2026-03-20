#!/bin/bash
##Gera carga no evaluation-service e mostra HPA escalando


hey -z 120s -c 200 http://localhost:30004/health