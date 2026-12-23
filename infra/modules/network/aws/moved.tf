moved {
  from = aws_vpc.this
  to   = aws_vpc.vpc
}

moved {
  from = aws_internet_gateway.this
  to   = aws_internet_gateway.internet
}

moved {
  from = aws_nat_gateway.this
  to   = aws_nat_gateway.nat
}
