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
#line 77 "NSPredicateParser.ym"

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
    BITOR = 274,                   /* BITOR  */
    BITXOR = 275,                  /* BITXOR  */
    BITAND = 276,                  /* BITAND  */
    PLUS = 277,                    /* PLUS  */
    MINUS = 278,                   /* MINUS  */
    TIMES = 279,                   /* TIMES  */
    DIVIDE = 280,                  /* DIVIDE  */
    POWER = 281,                   /* POWER  */
    ASSIGN = 282,                  /* ASSIGN  */
    COMMA = 283,                   /* COMMA  */
    DOLLAR = 284,                  /* DOLLAR  */
    PERCENT = 285,                 /* PERCENT  */
    BETWEEN = 286,                 /* BETWEEN  */
    CONTAINS = 287,                /* CONTAINS  */
    IN = 288,                      /* IN  */
    BEGINS_WITH = 289,             /* BEGINS_WITH  */
    ENDS_WITH = 290,               /* ENDS_WITH  */
    LIKE = 291,                    /* LIKE  */
    MATCHES = 292,                 /* MATCHES  */
    ANY = 293,                     /* ANY  */
    ALL = 294,                     /* ALL  */
    NONE = 295,                    /* NONE  */
    SOME = 296,                    /* SOME  */
    TRUE_PREDICATE = 297,          /* TRUE_PREDICATE  */
    FALSE_PREDICATE = 298,         /* FALSE_PREDICATE  */
    NULL_TOK = 299,                /* NULL_TOK  */
    TRUE_TOK = 300,                /* TRUE_TOK  */
    FALSE_TOK = 301,               /* FALSE_TOK  */
    SELF = 302,                    /* SELF  */
    SUBQUERY = 303,                /* SUBQUERY  */
    FIRST = 304,                   /* FIRST  */
    LAST = 305,                    /* LAST  */
    SIZE = 306,                    /* SIZE  */
    AT = 307,                      /* AT  */
    NUMBER = 308,                  /* NUMBER  */
    STRING = 309,                  /* STRING  */
    IDENTIFIER = 310,              /* IDENTIFIER  */
    CUSTOM_SELECTOR = 311,         /* CUSTOM_SELECTOR  */
    NEGATION = 312                 /* NEGATION  */
  };
  typedef enum yytokentype yytoken_kind_t;
#endif

/* Value type.  */
#if ! defined YYSTYPE && ! defined YYSTYPE_IS_DECLARED
union YYSTYPE
{
#line 97 "NSPredicateParser.ym"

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

#line 165 "NSPredicateParser.tab.h"

};
typedef union YYSTYPE YYSTYPE;
# define YYSTYPE_IS_TRIVIAL 1
# define YYSTYPE_IS_DECLARED 1
#endif




int predicate_parse (yyscan_t scanner, argBlock args, NSPredicate **predicate);


#endif /* !YY_PREDICATE_NSPREDICATEPARSER_TAB_H_INCLUDED  */
