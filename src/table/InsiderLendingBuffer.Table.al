table 50034 "Insider Lending Buffer"
{
    Caption = 'Insider Lending Buffer';
    TableType = Temporary;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
        }
        // 1 = A. New loans granted in the month, 2 = B. Loans previously granted, 3 = C. Loans guaranteed by insiders
        field(2; "Section No."; Integer)
        {
            Caption = 'Section No.';
        }
        field(3; "Section Caption"; Text[100])
        {
            Caption = 'Section Caption';
        }
        field(10; "Member No."; Code[20])
        {
            Caption = 'Member No.';
        }
        field(11; "Member Name"; Text[150])
        {
            Caption = 'Member Name';
        }
        field(12; "Position"; Text[80])
        {
            Caption = 'Position';
        }
        field(13; "Relationship"; Text[50])
        {
            Caption = 'Relationship';
        }
        field(20; "Loan No."; Code[20])
        {
            Caption = 'Loan No.';
        }
        field(21; "Product Description"; Text[50])
        {
            Caption = 'Product Description';
        }
        field(22; "Interest Rate"; Decimal)
        {
            Caption = 'Interest Rate';
        }
        field(23; "Approved Amount"; Decimal)
        {
            Caption = 'Approved Amount';
        }
        field(24; "Disbursement Date"; Date)
        {
            Caption = 'Disbursement Date';
        }
        field(25; "Installments"; Integer)
        {
            Caption = 'Installments';
        }
        field(30; "Outstanding Balance"; Decimal)
        {
            Caption = 'Outstanding Balance';
        }
        field(31; "Amount in Arrears"; Decimal)
        {
            Caption = 'Amount in Arrears';
        }
        field(32; "Days in Arrears"; Integer)
        {
            Caption = 'Days in Arrears';
        }
        field(33; "Classification"; Enum "LoanPerformanceIndicator")
        {
            Caption = 'Classification';
        }
        field(40; "Deposits"; Decimal)
        {
            Caption = 'Deposits';
        }
        field(41; "Security Type"; Text[50])
        {
            Caption = 'Security Type';
        }
        field(42; "Security Value"; Decimal)
        {
            Caption = 'Security Value';
        }
        field(43; "Security Shortfall"; Decimal)
        {
            Caption = 'Security Shortfall';
        }
        field(44; "Exceptions"; Text[250])
        {
            Caption = 'Exceptions';
        }
        // Section C: the insider who guarantees another member's loan.
        field(50; "Guarantor Member No."; Code[20])
        {
            Caption = 'Guarantor Member No.';
        }
        field(51; "Guarantor Name"; Text[200])
        {
            Caption = 'Guarantor Name';
        }
        field(52; "Guarantor Position"; Text[80])
        {
            Caption = 'Guarantor Position';
        }
        field(53; "Amount Guaranteed"; Decimal)
        {
            Caption = 'Amount Guaranteed';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(Sorting; "Section No.", "Member No.", "Loan No.")
        {
        }
    }
}
