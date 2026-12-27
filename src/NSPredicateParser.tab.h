/* A Bison parser, made by GNU Bison 3.8.2.  */

/* Bison interface for Yacc-like parsers in C

   Copyright (C) 1984, 1989-1990, 2000-2015, 2018-2021 Free Software Foundation,
   Inc.

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.  */

/* As a special exception, you may create a larger work that contains
   part or all of the Bison parser skeleton and distribute that work
   under terms of your choice, so long as that work isn't itself a
   parser generator using the skeleton or a modified version thereof
   as a parser skeleton.  Alternatively, if you modify or redistribute
   the parser skeleton itself, you may (at your option) remove this
   special exception, which will cause the skeleton and the resulting
   Bison output files to be licensed under the GNU General Public
   License without this special exception.

   This special exception was added by the Free Software Foundation in
   version 2.2 of Bison.  */

/* DO NOT RELY ON FEATURES THAT ARE NOT DOCUMENTED in the manual,
   especially those whose name start with YY_ or yy_.  They are
   private implementation details that can be changed or removed.  */

#ifndef YY_PREDICATE_NSPREDICATEPARSER_TAB_H_INCLUDED
# define YY_PREDICATE_NSPREDICATEPARSER_TAB_H_INCLUDED
/* Debug traces.  */
#ifndef YYDEBUG
# define YYDEBUG 0
#endif
#if YYDEBUG
extern int predicate_debug;
#endif
/* "%code requires" blocks.  */
#line 84 "NSPredicateParser.ym"

    #import <Foundation/NSPredicate.h>
    #import <Foundation/NSComparisonPredicate.h>
    #import <Foundation/NSExpression.h>

    #ifndef YY_TYPEDEF_YY_SCANNER_T
    #define YY_TYPEDEF_YY_SCANNER_T
    typedef void *yyscan_t;
    #endif

#if __BLOCKS__
    typedef id (^argBlock)(NSString *formatType);
#else
    typedef struct _PredicateArguments {
        id (*function)(void *context, NSString *formatType);
        void *context;
    } *argBlock;
#endif

#line 69 "NSPredicateParser.tab.h"

/* Token kinds.  */
#ifndef YYTOKENTYPE
# define YYTOKENTYPE
  enum yytokentype
  {
    YYEMPTY = -2,
    YYEOF = 0,                     /* "end of file"  */
    YYerror = 256,                 /* error  */
    YYUNDEF = 257,                 /* "invalid token"  */
    LPAREN = 258,                  /* LPAREN  */
    RPAREN = 259,                  /* RPAREN  */
    LCURLY = 260,                  /* LCURLY  */
    RCURLY = 261,                  /* RCURLY  */
    LSQUARE = 262,                 /* LSQUARE  */
    RSQUARE = 263,                 /* RSQUARE  */
    EQUAL = 264,                   /* EQUAL  */
    NOT_EQUAL = 265,               /* NOT_EQUAL  */
    LESS_THAN = 266,               /* LESS_THAN  */
    GREATER_THAN = 267,            /* GREATER_THAN  */
    LESS_THAN_OR_EQUAL = 268,      /* LESS_THAN_OR_EQUAL  */
    GREATER_THAN_OR_EQUAL = 269,   /* GREATER_THAN_OR_EQUAL  */
    AND = 270,                     /* AND  */
    OR = 271,                      /* OR  */
    NOT = 272,                     /* NOT  */
    PERIOD = 273,                  /* PERIOD  */
    TILDE = 274,                   /* TILDE  */
    BITOR = 275,                   /* BITOR  */
    BITXOR = 276,                  /* BITXOR  */
    BITAND = 277,                  /* BITAND  */
    LSHIFT = 278,                  /* LSHIFT  */
    RSHIFT = 279,                  /* RSHIFT  */
    PLUS = 280,                    /* PLUS  */
    MINUS = 281,                   /* MINUS  */
    TIMES = 282,                   /* TIMES  */
    DIVIDE = 283,                  /* DIVIDE  */
    POWER = 284,                   /* POWER  */
    ASSIGN = 285,                  /* ASSIGN  */
    COMMA = 286,                   /* COMMA  */
    DOLLAR = 287,                  /* DOLLAR  */
    PERCENT = 288,                 /* PERCENT  */
    BETWEEN = 289,                 /* BETWEEN  */
    CONTAINS = 290,                /* CONTAINS  */
    IN = 291,                      /* IN  */
    BEGINS_WITH = 292,             /* BEGINS_WITH  */
    ENDS_WITH = 293,               /* ENDS_WITH  */
    LIKE = 294,                    /* LIKE  */
    MATCHES = 295,                 /* MATCHES  */
    ANY = 296,                     /* ANY  */
    ALL = 297,                     /* ALL  */
    NONE = 298,                    /* NONE  */
    SOME = 299,                    /* SOME  */
    TRUE_PREDICATE = 300,          /* TRUE_PREDICATE  */
    FALSE_PREDICATE = 301,         /* FALSE_PREDICATE  */
    NULL_TOK = 302,                /* NULL_TOK  */
    TRUE_TOK = 303,                /* TRUE_TOK  */
    FALSE_TOK = 304,               /* FALSE_TOK  */
    SELF = 305,                    /* SELF  */
    SUBQUERY = 306,                /* SUBQUERY  */
    FUNCTION = 307,                /* FUNCTION  */
    TERNARY = 308,                 /* TERNARY  */
    CAST = 309,                    /* CAST  */
    FIRST = 310,                   /* FIRST  */
    LAST = 311,                    /* LAST  */
    SIZE = 312,                    /* SIZE  */
    AT = 313,                      /* AT  */
    NUMBER = 314,                  /* NUMBER  */
    STRING = 315,                  /* STRING  */
    IDENTIFIER = 316,              /* IDENTIFIER  */
    CUSTOM_SELECTOR = 317,         /* CUSTOM_SELECTOR  */
    NEGATION = 318                 /* NEGATION  */
  };
  typedef enum yytokentype yytoken_kind_t;
#endif

/* Value type.  */
#if ! defined YYSTYPE && ! defined YYSTYPE_IS_DECLARED
union YYSTYPE
{
#line 104 "NSPredicateParser.ym"

    NSPredicate *predicate;
    NSExpression *expression;
    NSMutableArray *mutableArray;
    NSString *string;
    NSNumber *number;
    struct {
        NSExpression *lhs;
        NSExpression *rhs;
        NSPredicateOperatorType type;
        NSComparisonPredicateOptions options;
        SEL customSelector;
    } comparison;
    struct {
        NSPredicateOperatorType type;
        NSComparisonPredicateOptions options;
        SEL customSelector;
    } operator;
    NSMutableString *stringLiteral;
    NSPredicateOperatorType operatorType;

#line 171 "NSPredicateParser.tab.h"

};
typedef union YYSTYPE YYSTYPE;
# define YYSTYPE_IS_TRIVIAL 1
# define YYSTYPE_IS_DECLARED 1
#endif




int predicate_parse (yyscan_t scanner, argBlock args, NSPredicate **predicate);


#endif /* !YY_PREDICATE_NSPREDICATEPARSER_TAB_H_INCLUDED  */
